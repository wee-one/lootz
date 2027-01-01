local colors = const.colors;
local inventory = require('core/inventory');
local model = require('digging/model');
local tracker = {};
local GYSAHL_GREENS = model.greensId;
local pendingDig;
local pendingBuy;
local attemptId = 0;
local digDebug = false;

local function trace(message)
    if digDebug then print('[Lootz dig] ' .. message); end
end

function tracker.reset(profileChanged)
    pendingDig = nil;
    if profileChanged then pendingBuy = nil; end
end

function tracker.toggleDebug()
    digDebug = not digDebug;
    return digDebug;
end

local function startCooldown(dig)
    -- Inventory and chat may confirm the same attempt in either order.
    if dig.cooldownStarted then return; end
    dig.cooldownStarted = true;
    model.digTime = os.clock() + model.rank.digCD;
end

local function finishDig()
    startCooldown(pendingDig);
    pendingDig = nil;
end

local function englishName(names)
    if type(names) == 'string' then return names; end
    return names and (names[1] or names[0]);
end

-- Only changes since the outgoing action belong to this attempt. Moves and
-- merges cancel out when all slot updates for an item have arrived.
tracker.inventoryChanged = function(changes)
    local dig = pendingDig;
    if not dig or not changes or os.clock() >= dig.expires then return; end
    for id, delta in pairs(changes) do
        local net = (dig.changes[id] or 0) + delta;
        dig.changes[id] = net ~= 0 and net or nil;
        if id == GYSAHL_GREENS and net == -1 then startCooldown(dig); end
        dig.settle = os.clock() + 0.4;
        if digDebug then
            trace(string.format('Item %d change %+d, net %+d', id, delta, net));
        end
    end
end;

local function rejectDig()
    pendingDig = nil;
    session.itemArrow = colors.dim;
    trace('Dig rejected');
end

-- Keep alternatives together so a dig can be recorded only once.
local function collectIgnored(dig, gain, reason)
    local items = {};
    for id, delta in pairs(dig.changes) do
        if delta > 0 and id ~= GYSAHL_GREENS and (not gain or id ~= gain.id) then
            local resource = AshitaCore:GetResourceManager():GetItemById(id);
            local name = resource and englishName(resource.Name);
            local why = reason or 'Another item matched the server result.';
            if not name or name == '' then
                name = 'Item #' .. id;
                why = 'Item name unavailable.';
            elseif delta > 1 then
                why = 'Expected one item, received ' .. delta .. '.';
            end
            table.insert(items, {id=id, name=name, reason=why});
        end
    end
    if #items > 0 then
        table.insert(model.ignoredDigs, {id=dig.id, zone=dig.zone, historyRow=dig.historyRow, items=items,
            previous=gain and gain.name, previousId=gain and gain.id});
    end
end

-- Only the item identified by the local result can be recorded automatically.
-- Let sorting settle first, including when the last Green frees an item slot.
local function resolveDig(dig)
    if dig.conflict or dig.changes[GYSAHL_GREENS] ~= -1 then return; end
    local item = dig.item;
    if dig.miss or (dig.missPacket and dig.completed) then
        if not item and not dig.lost then
            finishDig();
            model.recordMiss();
            trace('Miss');
        end
    elseif dig.lost or dig.discard then
        if not item or not dig.changes[item.id] then
            local name = item and item.name or dig.lost;
            finishDig();
            model.recordDiscard(name,dig);
            trace('Inventory full, discarded ' .. name);
        end
    elseif item and dig.changes[item.id] == 1 then
        finishDig();
        trace('Recorded item ' .. item.id .. ' (' .. item.name .. ')');
        model.recordDugItem(item,nil,nil,dig);
        collectIgnored(dig, item);
    end
end

tracker.update = function()
    -- Check the net gain after inventory packets settle, in either reply order.
    if pendingBuy then
        local now = os.clock();
        if now > pendingBuy.expires then
            pendingBuy = nil;
        elseif pendingBuy.confirmed and inventory.ready
            and (inventory.totals[GYSAHL_GREENS] or 0) == pendingBuy.before + pendingBuy.count then
            tracker.onPurchase(now);
            pendingBuy = nil;
        end
    end
    local dig = pendingDig;
    if not dig then return; end
    local now = os.clock();
    if now < dig.settle and now < dig.expires then return; end
    resolveDig(dig);
    if not pendingDig then return; end
    if now >= dig.expires or dig.conflict then
        collectIgnored(dig, nil, dig.conflict and 'Conflicting dig results.' or 'Dig confirmation timed out.');
        pendingDig = nil;
        return;
    end
    if dig.obtained and dig.item and not dig.discard and not dig.lost and not dig.rechecked
        and not dig.changes[dig.item.id] then
        dig.rechecked = true;
        trace('Checking inventory for a missing gain');
        tracker.inventoryChanged(inventory.resync());
    end
    dig.settle = now + 0.4;
end;

tracker.textIn = function(e)
    local msg = e.message or '';
    if not e.injected and msg:find('You have maxed your player digging',1,true) then model.markMaxed(); end
    if pendingDig and os.clock() < pendingDig.expires and not e.injected then
        local lost = msg:gsub('[^ -~]', ''):match('You dig up (.-), but your inventory is full');
        if lost then
            pendingDig.lost = lost:gsub('^an? ', '');
            pendingDig.settle = os.clock() + 0.4;
        elseif msg:find('Obtained:', 1, true) and not msg:lower():match(' gil%.') then
            -- Only a hint to resync a missing inventory packet, never proof of a find.
            pendingDig.obtained = true;
        elseif msg:match('You dig and you dig') then
            pendingDig.miss = true;
            pendingDig.settle = os.clock() + 0.4;
        elseif msg:find('You have already dug in this area recently.', 1, true) then
            startCooldown(pendingDig);
            rejectDig();
        elseif msg:match('You must wait longer ') or
            msg:match("You don't have any ") or
            msg:match('The zone has nothing ') or
            msg:match('You have maxed your player digging ') or
            msg:match('You cannot dig here%.') then
            rejectDig();
        end
    end

    -- Read the resulting skill, skipping the increase amount and any chat prefix.
    local increase = not e.injected and msg:gsub('[^ -~]', ''):match('Chocobo Digging skill increases (.+)');
    if increase then
        local numbers = increase:gmatch('%d+%.?%d*');
        local first = numbers();
        local level = tonumber(numbers() or (increase:match('^to%s+') and first));
        if level and level <= 100 then
            model.recordSkill(level, pendingDig and pendingDig.zone);
        end
    end

end;

-- Miss message IDs are zone-specific. Only use verified pairs without chat.
local missMessages = {[110]=40032, [117]=40032, [118]=40051, [119]=40032, [120]=40040};

local function readResult(dig, e)
    local data = e.data;
    local size = math.min(e.size or #data, #data);
    if size < 8 or dig.player == 0 or struct.unpack('I', data, 5) ~= dig.player then return; end
    if e.id == 0x029 then
        -- Chat filters may block the local "too soon" response.
        if size >= 26 and struct.unpack('I', data, 9) == dig.player
            and struct.unpack('H', data, 25) == 94 then rejectDig(); end
        return;
    end
    -- A filtered miss still requires a separate completion and a spent Green.
    if e.blocked and e.id ~= 0x036 then return; end
    if e.id == 0x02F and size >= 12 then
        dig.completed = true;
        startCooldown(dig);
    elseif e.id == 0x036 and size >= 13 and data:byte(13) == 0
        and struct.unpack('H', data, 11) == missMessages[dig.zone] then
        dig.missPacket = true;
    elseif e.id == 0x02A and size >= 28 and struct.unpack('I', data, 13) == 0 then
        local id = struct.unpack('I', data, 9);
        if id < 1 or id > 65535 or id == GYSAHL_GREENS then return; end
        local resource = AshitaCore:GetResourceManager():GetItemById(id);
        local name = resource and englishName(resource.Name);
        if not name or name == '' then return; end
        local discard = dig.full and dig.zone == 120 and struct.unpack('H', data, 27) == 40038;
        if dig.item and (dig.item.id ~= id or dig.discard ~= discard) then dig.conflict = true; end
        dig.item, dig.discard = {id=id, name=name}, discard;
    else
        return;
    end
    dig.settle = os.clock() + 0.4;
end

tracker.packetIn = function(e)
    if e.id == 0x00B or e.id == 0x00A then
        pendingBuy = nil;
        model.pauseTimer();
        if pendingDig then resolveDig(pendingDig); end
        if pendingDig then collectIgnored(pendingDig, nil, 'Zone changed before confirmation.'); end
        pendingDig = nil;
        model.setRank();
        model.zoneTime = math.floor(os.clock() + model.rank.zoneCD + 1);
        tracker.onZone();
        return;
    end
    if e.id == 0x03F and pendingBuy and not e.blocked and not e.injected then
        local data = e.data;
        if math.min(e.size or #data, #data) >= 12
            and struct.unpack('H', data, 5) == pendingBuy.slot
            and struct.unpack('I', data, 9) == pendingBuy.count then
            pendingBuy.confirmed = true;
        end
    end
    if pendingDig and not e.injected and os.clock() < pendingDig.expires
        and (e.id == 0x02A or e.id == 0x029 or e.id == 0x02F or e.id == 0x036) then
        readResult(pendingDig, e);
    end
end;

tracker.packetOut = function(e)
    if e.blocked or not inventory.ready then return; end
    if e.id == 0x083 then
        local data = e.data_modified or e.data;
        pendingBuy = nil;
        if math.min(e.size or #data, #data) < 11 then return; end
        local count = struct.unpack('I', data, 5);
        if count > 0 then
            pendingBuy = {slot=data:byte(11), count=count, expires=os.clock()+2,
                before=inventory.totals[GYSAHL_GREENS] or 0};
        end
        return;
    end
    if e.id == 0x05B and pendingDig and not pendingDig.item then
        resolveDig(pendingDig);
        if pendingDig then rejectDig(); end
        return;
    end
    if e.id ~= 0x01A then return; end
    local data = e.data_modified or e.data;
    if math.min(e.size or #data, #data) < 12 or struct.unpack('H', data, 11) ~= 17 then return; end
    pendingBuy = nil;

    if not model.checkDailyReset() then return; end
    if pendingDig then resolveDig(pendingDig); end
    if pendingDig then collectIgnored(pendingDig, nil, 'Next dig started before confirmation.'); end
    local party = AshitaCore:GetMemoryManager():GetParty();
    local now = os.clock();
    model.saveTimer(now);
    trace('Dig started');
    tracker.onStart();
    attemptId = attemptId + 1;
    pendingDig = { id=attemptId, expires=now+6, settle=now+0.4, changes={},
        player=party:GetMemberServerId(0) or 0, zone=party:GetMemberZone(0),
        full=inventory.freeSlots()==0 };
end;

return tracker;

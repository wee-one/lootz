-- Observe original server packets even when a log formatter hides their text.
local session = {};
local slots, batch, gains = {}, {}, {};
local batchStart, settledAt;
local lastDefeat;
local defeatWindowMs=100;

local function playerId()
    return AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0);
end

local function uint(data, offset, size)
    local n = 0;
    for i = offset + size, offset + 1, -1 do n = n * 256 + data:byte(i); end
    return n;
end

-- A reload can happen while items are already being lotted.
function session.seedSlot(slot, item)
    slots[slot] = item;
end

local function action(e, player)
    if #e.data < 30 or uint(e.data, 5, 4) ~= player then return; end
    local raw = e.data_raw or e.data:totable();
    local function bits(offset, width)
        return ashita.bits.unpack_be(raw, 0, offset, width);
    end
    -- Steal and Mug each have one target and one primary result.
    if bits(72, 6) ~= 1 or bits(182, 4) == 0 then return; end
    local message, value = bits(230, 10), bits(213, 17);
    if message == 153 then return 'steal', 0; end
    if message == 125 and value > 0 then return 'steal', value; end
    if (message == 129 or message == 244) and bits(82,4)==3 and bits(86,32)==45 then
        return 'mug', message==129 and value or 0;
    end
end

function session.clearDefeat()
    lastDefeat=nil;
end

local function rememberDefeat(data,player)
    local now=ashita.time.clock().ms;
    local ambiguous=lastDefeat and now-lastDefeat.time<=defeatWindowMs;
    -- An unresolved or competing defeat must also invalidate the previous match.
    lastDefeat={time=now};
    if ambiguous or uint(data,4,4)~=player then return; end
    local target,index=uint(data,8,4),uint(data,22,2);
    if target==0 or target==player or index==0 or index>=0x900 then return; end
    local entities=AshitaCore:GetMemoryManager():GetEntity();
    if not entities or entities:GetServerId(index)~=target then return; end
    local name=(entities:GetName(index) or ''):gsub('%z.*',''):match('^%s*(.-)%s*$');
    if name~='' then lastDefeat.name=name; end
end

function session.reset()
    session.clearDefeat();
    slots, batch, gains = {}, {}, {};
    batchStart, settledAt = nil, nil;
end

function session.receive(e, changes)
    local id, data = e.id, e.data;
    if e.injected then return; end
    if id == 0x00A or id == 0x00B then
        session.reset();
        return;
    end
    if changes then
        batchStart = batchStart or ashita.time.clock().ms;
        for item, delta in pairs(changes) do
            batch[item] = (batch[item] or 0) + delta;
        end
    end
    if id == 0x01D then
        if batchStart then
            gains, settledAt = batch, batchStart;
            batch, batchStart = {}, nil;
        end
        return;
    end
    if id == 0x0D2 and #data >= 22 then
        local slot = data:byte(21);
        if slot < 10 then slots[slot] = uint(data, 16, 2); end
        return;
    end
    if id ~= 0x0D3 and id ~= 0x028 and id ~= 0x029 then return; end
    local player = playerId();
    if not player or player == 0 then return; end
    if id == 0x028 then return action(e, player); end
    if id == 0x029 and #data >= 26 then
        local message = uint(data, 24, 2) % 32768;
        if message==6 then
            rememberDefeat(data,player);
            return;
        end
        if (message == 565 and uint(data, 8, 4) == player)
            or (message == 582 and uint(data, 4, 4) == player) then
            local amount = uint(data, 12, 4);
            local defeat=lastDefeat;
            session.clearDefeat();
            if amount > 0 then
                -- Only the self-addressed 565 payout matches the captured kill rewards.
                if defeat and message==565 and uint(data,4,4)==player
                    and ashita.time.clock().ms-defeat.time<=defeatWindowMs then
                    return 'gil',amount,defeat.name;
                end
                return 'gil',amount;
            end
        end
    elseif id == 0x0D3 and #data >= 22 then
        local slot, status = data:byte(21, 22);
        local item = slots[slot];
        if status == 1 or status == 2 then slots[slot] = nil; end
        if status ~= 1 or uint(data, 4, 4) ~= player or not item or item == 0 then return; end
        -- Only a net gain in the matching inventory batch can consume an award.
        if settledAt and ashita.time.clock().ms - settledAt <= 100 and (gains[item] or 0) > 0 then
            gains[item] = gains[item] - 1;
            return 'drop', item;
        end
    end
end

return session;

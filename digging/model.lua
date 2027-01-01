local colors = const.colors;
local inventory = require('core/inventory');
local data = require('digging/data');
local model = {
    greensId = 4545,
    digTime = 0,
    zoneTime = os.clock() + 13,
    ignoredDigs = {},
    missCount = 0,
    lastItem    = '',
    lastItemVal = 0,
    sessionStart = os.clock(),
};

model.itemValues = require('utils/itemprices').digging;
local historyLimit = 1000;

function model.getItemValue(itemName)
    if (itemName == nil or itemName == '') then
        return 0;
    end
    return data.value(itemName, model.itemValues);
end

local function getJstDate()
    return os.date('!%Y-%m-%d', os.time() + (9 * 3600));
end

local function ensureDiggingSession()
    if (global.session.digging == nil) then
        global.session.digging = T{};
    end
    if (global.session.digging.items == nil) then
        global.session.digging.items = T{};
    end
    if (global.session.digging.level == nil) then global.session.digging.level = 0; end
    if (global.session.digging.fail == nil) then global.session.digging.fail = 0; end
    if (global.session.digging.success == nil) then global.session.digging.success = 0; end
    if (global.session.digging.greens == nil) then global.session.digging.greens = 0; end
    if (global.session.digging.greensCost == nil) then global.session.digging.greensCost = 62; end
end

local activeSince, rateAt, average, hourly;

function model.saveTimer(now)
    if activeSince then
        local d=global.session.digging;
        d.activeSeconds=(d.activeSeconds or 0)+math.max(0,now-activeSince);
        activeSince=now;
    end
    global.manageSettings.save();
end

function model.pauseTimer()
    if activeSince then
        model.saveTimer(os.clock());
        activeSince=nil;
    end
end

-- Bind the loaded table to its profile. Ashita may already have changed
-- its current path while the player and bags are still being initialized.
local loadedProfile;
local function profileName()
    local settings=global.manageSettings;
    if not settings or not settings.settings_path then return; end
    return settings.settings_path():lower():match('([^/\\]+)[/\\]*$');
end

local function verifiedCharacter()
    if not inventory.ready or not loadedProfile then return; end
    local party=AshitaCore:GetMemoryManager():GetParty();
    local name,id=party:GetMemberName(0),party:GetMemberServerId(0);
    if not name or name=='' or not id or id<=0 then return; end
    if loadedProfile==(name:lower()..'_'..id) and loadedProfile==profileName() then return name; end
end

function model.loadSettings()
    loadedProfile=profileName();
    activeSince, rateAt = nil, nil;
    model.ignoredDigs, model.missCount = {}, 0;
    model.onReset(true);
    model.lastItem, model.lastItemVal, model.lastDiscarded = '', 0, false;
    ensureDiggingSession();
    data.loadCatalog(model.itemValues);
    model.setRank();
end

function model.maxedToday()
    local date = global.session.digging.maxedDate;
    return date and date == getJstDate();
end

function model.markMaxed()
    local d = global.session.digging;
    if not model.maxedToday() then
        d.maxedDate = getJstDate();
        activeSince = nil;
        global.manageSettings.save();
    end
end

function model.checkDailyReset()
    local name=verifiedCharacter();
    if not name then return false; end
    local d,today=global.session.digging,getJstDate();
    if not d.lastDate or d.lastDate=='' then
        d.lastDate=today;
        global.manageSettings.save();
    elseif d.lastDate~=today then
        -- Only a forward date transition can end a valid session.
        if type(d.lastDate)=='string' and d.lastDate:match('^%d%d%d%d%-%d%d%-%d%d$') and d.lastDate<today then
            model.resetSession('JST day changed');
        else
            d.lastDate=today;
            global.manageSettings.save();
        end
    end
    return true;
end
local function recordGreen()
    -- Refresh rates on the next draw after a find, discard or confirmed miss.
    rateAt=nil;
    local d = global.session.digging;
    d.greens = d.greens + 1;
    d.greensAllTime = d.greensAllTime + 1;
end

local function recordFind()
    local d = global.session.digging;
    d.success = d.success + 1;
    recordGreen();
    if d.success >= model.rank.itemLimit then model.markMaxed(); end
end

local function addHistory(event,zoneId)
    local d=global.session.digging;
    d.history=d.history or T{};
    event.zone=zoneId or AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0);
    while #d.history>=historyLimit do
        table.remove(d.history,1);
    end
    d.history[#d.history+1]=event;
    if d.autoScroll~=false then model.onHistory(); end
end

function model.recordDugItem(item, previous, previousId, attempt)
    local itemName = item.name;
    ensureDiggingSession();
	if itemName == nil then return end;
    local val = model.getItemValue(itemName);
    model.lastItem    = itemName;
    model.missCount = 0;
    model.onItem(itemName);
    model.lastItemVal = val;
    model.lastDiscarded = false;

    local savedItems = global.session.digging.items;
    if previous and (savedItems[previous] or 0) > 0 then
        -- Correct an automatic pick without charging another green.
        rateAt=nil;
        local count = savedItems[previous];
        savedItems[previous] = count > 1 and count - 1 or nil;
        local entry = global.session.digCatalog[previous:lower()];
        if entry then entry.count = math.max(0, entry.count - 1); end
        if attempt.historyRow then
            attempt.historyRow.name,attempt.historyRow.id=itemName,item.id;
        end
    else
        recordFind();
        attempt.historyRow=T{name=itemName,id=item.id};
        addHistory(attempt.historyRow,attempt.zone);
    end
    savedItems[itemName] = (savedItems[itemName] or 0) + 1;
    data.record(itemName);

    global.manageSettings.save();

    tools.addObtainHistory(itemName, 'digging', previous and previousId, item.id);
    session.itemArrow  = colors.white;
    session.gilArrow   = colors.dim;
    session.stealArrow = colors.dim;
end

function model.missesSinceFind()
    return model.missCount;
end

model.resetSession = function(reason)
    local name=verifiedCharacter();
    if not name then
        if not reason then print('[Lootz] Waiting for character settings. Try the reset again after zoning.'); end
        return;
    end
    local previous=global.session.digging.lastDate or 'unset';
    activeSince, rateAt = nil, nil;
    model.ignoredDigs, model.missCount = {}, 0;
    model.onReset(false);
    ensureDiggingSession();
    global.session.digging.activeSeconds=0;
    global.session.digging.items   = T{};
    global.session.digging.success = 0;
    global.session.digging.discarded = 0;
    global.session.digging.discardedItems = T{};
    global.session.digging.fail    = 0;
    global.session.digging.greens  = 0;
	global.session.digging.lastDate = getJstDate();
    model.lastItem               = '';
    model.lastItemVal            = 0;
    model.lastDiscarded          = false;
    model.sessionStart           = os.clock();
    global.manageSettings.save();
    print(('[Lootz] Digging session reset. %s | %s | saved %s | JST %s'):format(
        name,reason or 'manual /lootz digreset',previous,global.session.digging.lastDate));
end;

model.level = {
    { title = 'Amateur',    digCD = 16 }, -- 1
    { title = 'Recruit',    digCD = 11 }, -- 2
    { title = 'Initiate',   digCD = 6  }, -- 3
    { title = 'Novice',     digCD = 1  }, -- 4
    { title = 'Apprentice', digCD = 0  }, -- 5
    { title = 'Journeyman', digCD = 0  }, -- 6
    { title = 'Craftsman',  digCD = 0  }, -- 7
    { title = 'Artisan',    digCD = 0  }, -- 8
    { title = 'Adept',      digCD = 0  }, -- 9
    { title = 'Veteran',    digCD = 0  }, -- 10
    { title = 'Expert',     digCD = 0  }, -- 11
};

model.setRank = function()
    model.index = math.floor(global.session.digging.level / 10)+1;
    model.rank = model.level[model.index];
    model.rank.itemLimit = 100 + (math.floor(global.session.digging.level / 10) * 10);
    model.rank.zoneCD    = 58 - (5 * math.floor(global.session.digging.level / 10));
end;

-- A discarded result consumes the attempt and a Green, but never enters the
-- received-item catalog, drop history, or gross gil calculation.
function model.recordDiscard(name, dig)
    addHistory(T{name=name,id=dig.item and dig.item.id,lost=true},dig.zone);
    ensureDiggingSession();
    recordFind();
    local d = global.session.digging;
    d.discarded = (d.discarded or 0) + 1;
    d.discardedItems = d.discardedItems or T{};
    d.discardedItems[name] = (d.discardedItems[name] or 0) + 1;
    model.missCount = 0;
    model.lastItem, model.lastItemVal, model.lastDiscarded = name, 0, true;
    model.onItem(name);
    session.itemArrow = colors.dim;
    global.manageSettings.save();
end

function model.recordMiss()
    model.missCount = model.missCount + 1;
    if global.session.digging.autoScroll~=false then model.onHistory(); end
    session.itemArrow = colors.dim;
    global.session.digging.fail = global.session.digging.fail + 1;
    recordGreen();
    global.manageSettings.save();
end

function model.setSkill(level)
    ensureDiggingSession();
    global.session.digging.level = level;
    global.manageSettings.save();
    model.setRank();
end

function model.recordSkill(level, zone)
    addHistory(T{level=level},zone);
    model.setSkill(level);
end

function model.stats(d,now,mounted,net,attempts)
    if not mounted then model.pauseTimer(); end
    local elapsed=d.activeSeconds or 0;
    if mounted and activeSince then elapsed=elapsed+math.max(0,now-activeSince); end
    if not rateAt or elapsed-rateAt>=10 then
        average=attempts>0 and net/attempts or 0;
        hourly=elapsed>0 and math.floor(net*3600/elapsed) or nil;
        rateAt=elapsed;
    end
    return elapsed,average,hourly;
end

function model.resumeTimer(elapsed, now)
    global.session.digging.activeSeconds, activeSince = elapsed, now;
end

return model;

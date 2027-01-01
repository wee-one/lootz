-- Character-local snapshots. Session and Pool History share incoming pool events
-- but either set of counts may expire without affecting the other.
local retention=require('utils/retention');
local chest=require('utils/chest');
local session=require('session');
local state={};
local nextCheck,dirty,lastDeadline;

local function pauseWatches()
    for _,term in ipairs(global.session.farmTerms or {}) do term.enabled=false; end
end

local function activity(pool)
    local c=global.session;
    local policy=pool and c.poolHistoryState or c.sessionState;
    policy.lastAction=os.time();
    if not pool or retention.keep(policy) then dirty=true; end
end

function state.watchChanged()
    activity(false);
    state.save();
end

local function snapshot()
    local c=global.session;
    local stats,history=c.sessionState,c.poolHistoryState;
    local slots;
    if retention.keep(stats) or retention.keep(history) then slots=tools.slotSnapshot(); end
    stats.retained=nil;
    stats.events=tools.sessionHistory;
    if retention.keep(stats) then
        local remaining=chest.deadline-ashita.time.clock().ms;
        stats.retained={
            obtained=tools.obtainHistory,stolen=tools.stolenHistory,stolenList=tools.stolenList,
            watch=tools.watchHistory,slots=slots,gil=tools.gil,stealCount=session.stealCount,
            mugCount=session.mugCount,approximate=chest.approximate,
            chestUntil=remaining>0 and os.time()+remaining/1000 or nil,
        };
        session.saveRecasts(stats.retained);
    end
    history.retained=retention.keep(history) and {
        counts=tools.dropHistory,list=tools.dropList,slots=slots,
    } or nil;
end

function state.save()
    snapshot();
    global.save();
    dirty=false;
end

local function clearSession()
    session.reset(false);
    pauseWatches();
    global.session.sessionState.lastAction=nil;
    lastDeadline=0;
end

local function clearHistory()
    tools.resetPoolHistory();
    global.session.poolHistoryState.lastAction=nil;
end

function state.reset()
    clearSession();
    clearHistory();
    state.save();
end

function state.update(force)
    local now=os.time();
    if lastDeadline~=chest.deadline then
        lastDeadline=chest.deadline;
        if lastDeadline>0 then activity(false); end
    end
    if not force and nextCheck==now then return; end
    nextCheck=now;
    if retention.expired(global.session.sessionState,now) then clearSession(); dirty=true; end
    if retention.expired(global.session.poolHistoryState,now) then clearHistory(); dirty=true; end
    if dirty or force then state.save(); end
end

function state.load()
    local c=global.session;
    c.sessionState=c.sessionState or T{};
    c.poolHistoryState=c.poolHistoryState or T{};
    local stats,history=c.sessionState,c.poolHistoryState;
    session.reset(true);
    tools.resetPoolHistory();
    -- Recover legacy events even when the session totals have expired.
    tools.sessionHistory=stats.events or (stats.retained and stats.retained.events) or {};
    while #tools.sessionHistory>1000 do table.remove(tools.sessionHistory,1); end
    local s=retention.keep(stats) and not retention.expired(stats) and stats.retained;
    local h=retention.keep(history) and not retention.expired(history) and history.retained;
    if s then
        tools.obtainHistory,tools.watchHistory=s.obtained,s.watch;
        tools.stolenHistory,tools.stolenList=s.stolen,s.stolenList;
        tools.gil=s.gil;
        session.loadRecasts(s);
        session.stealCount,session.mugCount=s.stealCount,s.mugCount;
        -- Highlights belong to the live award batch only.
        for _,entry in pairs(tools.obtainHistory) do entry.latest,entry.recent={},{}; end
        if s.chestUntil and s.chestUntil>os.time() then
            chest.deadline=ashita.time.clock().ms+(s.chestUntil-os.time())*1000;
            chest.approximate=s.approximate;
        end
    else
        stats.lastAction=nil;
        pauseWatches();
    end
    if h then
        tools.dropHistory,tools.dropList=h.counts,h.list;
    else
        history.lastAction=nil;
    end
    tools.restoreSlots((h and h.slots) or (s and s.slots),s,h);
    lastDeadline=chest.deadline;
    nextCheck,dirty=nil,false;
    tools.activity=activity;
    state.save();
end

return state;

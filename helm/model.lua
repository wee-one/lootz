local tracker=require('helm/tracker');
local prices=require('utils/itemprices');
local settings=require('settings');
local zoneLabels=require('helm/zonelabels');
local model={baseCap=200,historyLimit=1000};
-- HELMdiel tool purchase prices, in gil per tool. Both pickaxe activities
-- use the same unit price but maintain independent session totals.
local toolDefaults={[1020]=400,[605]=180,[1021]=344};
local activeKey,startedAt;
local retention=require('utils/retention');
local alias='helm';
local capLog;
local function levelKey(level) return ('%.1f'):format(level); end
-- Community estimates, grouped by the zone's skill threshold.
-- https://github.com/KisamMeow/HELMdiel/blob/main/data.lua
local thresholds={
    harvesting={[115]=10,[145]=20,[123]=40,[124]=40,[51]=60,[52]=60},
    excavation={[117]=10,[173]=20,[198]=20,[7]=40,[54]=60,[68]=60},
    logging={[2]=10,[101]=10,[104]=20,[118]=20,[123]=20,[140]=20,
        [24]=40,[25]=40,[124]=40,[65]=60,[79]=60},
    mining={[142]=10,[172]=10,[143]=20,[196]=20,[11]=40,[12]=40,[205]=40,[61]=60,[62]=60},
};
function model.skillCap(key,zone)
    return model.config.skillCaps[key][zone] or thresholds[key][zone];
end
function model.setSkillCap(key,zone,value,used)
    if not thresholds[key] or not zone or zone<=0 then return false; end
    if value and (value<1 or value~=math.floor(value)) then return false; end
    if used~=nil and (not value or used<0 or used~=math.floor(used)) then return false; end
    model.config.skillCaps[key][zone]=value;
    model.zoneLabels=zoneLabels(thresholds,model.config.skillCaps);
    if used~=nil then return model.setFatigue(key,zone,used); end
    model.save();
    return true;
end
function model.zones(key,current)
    local list,seen={current},{[current]=true};
    for _,source in ipairs({thresholds[key],model.config.skillCaps[key],model.config.fatigue[key],model.config.caps[key]}) do
        for zone in pairs(source) do
            if not seen[zone] then list[#list+1]=zone; seen[zone]=true; end
        end
    end
    table.sort(list,function(a,b)
        if a==b then return false; end
        if a==current or b==current then return a==current; end
        local ca,cb=model.skillCap(key,a) or math.huge,model.skillCap(key,b) or math.huge;
        if ca~=cb then return ca<cb; end
        return a<b;
    end);
    return list;
end
-- Gatherer's Discipline II-IV. Only use documented ranks within their ten-level band.
local published={
    harvesting={
        [115]={[20]=250,[30]=300,[40]=350}, -- West Sarutabaruta
        [145]={[30]=250,[40]=300},          -- Giddeus
    },
};
function model.publishedCap(key,zone,level)
    local ranks=published[key] and published[key][zone];
    if ranks then return ranks[math.floor(level/10)*10]; end
end
local function startingCap(key,zone,level)
    local known=model.publishedCap(key,zone,level);
    if known then return known,false; end
    local threshold=model.skillCap(key,zone);
    if not threshold then return model.baseCap,true; end
    return model.baseCap+50*math.max(0,math.floor((level-threshold)/10)),true;
end
local function logCap(key,zone,level,count,evidence)
    local name=AshitaCore:GetResourceManager():GetString('zones.names',zone) or '';
    local header=not ashita.fs.exists(capLog) and 'activity,zone_id,zone,skill_level,observed_cap,evidence\r\n' or '';
    local row=('%s,%d,"%s",%s,%s,%s\r\n'):format(key,zone,name:gsub('"','""'),level,
        count>0 and tostring(count) or '',evidence);
    local file=io.open(capLog,'ab');
    if file then
        local written=file:write(header..row);
        local closed=file:close();
        if written and closed then return true; end
    end
    print('[Lootz] Could not append to '..capLog);
    return false;
end
local function zoneCaps(key,zone)
    local caps=model.config.caps[key];
    caps[zone]=caps[zone] or T{};
    return caps[zone];
end

-- A successful roll restores one point elsewhere even when the bag was full.
-- Session resets and elapsed time never touch these counters.
local function advance(zones,zone)
    for id,state in pairs(zones) do
        if id~=zone then
            state.used=math.max(0,state.used-1);
            state.tracked=math.max(0,(state.tracked or 0)-1);
            state.warning=nil;
        end
    end
    local current=zones[zone] or T{used=0};
    current.used=current.used+1;
    -- Only count observed rolls in shared observations. The HUD may have
    -- synchronized its estimate to a manual or assumed cap after a warning.
    current.tracked=(current.tracked or 0)+1;
    current.warning=nil;
    zones[zone]=current;
end

function model.builtIn(key,zone)
    return thresholds[key][zone]~=nil;
end

function model.setFatigue(key,zone,used)
    if not model.skillCap(key,zone) or used<0 or used~=math.floor(used) then return false; end
    -- A manual correction is not evidence for automatic cap learning.
    local states=model.config.fatigue[key];
    local state=states[zone] or T{};
    state.used,state.tracked,state.warning=used,0,nil;
    states[zone]=state;
    model.save();
    return true;
end

local function emptySession()
    return T{items=T{},lost=T{},broken=0,total=0,elapsedMs=0};
end

function model.name(id)
    if not model.names[id] then
        local item=AshitaCore:GetResourceManager():GetItemById(id);
        local names=item and item.Name;
        local name=type(names)=='string' and names or names and (names[1] or names[0]);
        if not name or name=='' then return 'Item #'..id; end
        model.names[id]=name;
    end
    return model.names[id];
end

local function configure(config)
    activeKey,startedAt=nil,nil;
    config.scale=math.min(2,math.max(0.1,config.scale or 1));
    if config.windowScale then config.windowScale=math.min(2,math.max(0.1,config.windowScale)); end
    config.toolPrices=config.toolPrices or T{};
    for id,price in pairs(toolDefaults) do
        if config.toolPrices[id]==nil then config.toolPrices[id]=price; end
    end
    local splitHistory=false;
    model.config=config;
    local timedOut=retention.expired(config);
    local discard=timedOut or not retention.keep(config);
    model.session=not discard and config.retained or T{};
    if discard then config.lastAction,config.retained=nil,nil; end
    model.names={};
    config.fatigue=config.fatigue or T{};
    config.caps=config.caps or T{};
    config.skillCaps=config.skillCaps or T{};
    config.lifetime=config.lifetime or T{};
    local folder=settings.settings_path():gsub('[/\\]+$','');
    local root=folder:match('^(.*[/\\])[^/\\]+$');
    capLog=root..'helmcaps.csv';
    prices.loadHelm(root,model.name);
    for _,key in ipairs(tracker.order) do
        config.history[key]=config.history[key] or T{};
        config.lifetime[key]=config.lifetime[key] or T{};
        config.caps[key]=config.caps[key] or T{};
        config.skillCaps[key]=config.skillCaps[key] or T{};
        local migrate=not config.fatigue[key];
        if migrate then config.fatigue[key]=T{}; end
        local list=T{};
        for _,row in ipairs(config.history[key]) do
            if migrate and (row.item or row.tooLow) and not row.standard then advance(config.fatigue[key],row.zone); end
            if row.item and not row.lost then
                config.catalog[row.item]=true;
            end
            -- Older profiles stored the skill-up on the find itself.
            if row.item and row.level then
                splitHistory=true;
                list[#list+1]=T{item=row.item,zone=row.zone};
                list[#list+1]=T{level=row.level,zone=row.zone};
            else
                list[#list+1]=row;
            end
        end
        config.history[key]=list;
        if #list>model.historyLimit then
            local recent=T{};
            for i=#list-model.historyLimit+1,#list do recent[#recent+1]=list[i]; end
            config.history[key]=recent;
        end
        config.levels[key]=config.levels[key] or 0;
        -- Preserve zone-specific evidence from before continuous learning.
        for zone,state in pairs(config.fatigue[key]) do
            if state.observedCap and state.observedLevel then
                local caps=zoneCaps(key,zone);
                local level=levelKey(state.observedLevel);
                caps[level]=math.max(caps[level] or 0,state.observedCap);
                state.observedCap,state.observedLevel=nil,nil;
            elseif state.used>model.baseCap and not config.zoneCapsMigrated then
                local caps=zoneCaps(key,zone);
                local level=levelKey(config.levels[key]);
                caps[level]=math.max(caps[level] or 0,state.used);
            end
        end
        local s=model.session[key] or emptySession();
        s.scrollTo,s.followHistory=nil,nil;
        model.session[key]=s;
    end
    for id in pairs(config.catalog) do prices.observe(model.name(id),'helm'); end
    model.zoneLabels=zoneLabels(thresholds,config.skillCaps);
    if timedOut or splitHistory or not config.zoneCapsMigrated then
        config.zoneCapsMigrated=true;
        settings.save(alias);
    end
    if model.changed then model.changed(); end
end
configure(settings.load(T{horizon=false,levels=T{},history=T{},catalog=T{},mode='auto',
    scale=1,transparency=15,expanded=true,showZones=false,showIcons=true,scrollItems=true,visibleItems=10},alias));
settings.register(alias,'helm_profile',configure);

function model.save()
    local c=model.config;
    if retention.keep(c) then
        c.retained=model.session;
    else
        c.retained=nil;
    end
    settings.save(alias);
end

function model.clearSession(key)
    if activeKey==key then model.stopTimer(); end
    model.session[key]=emptySession();
    model.save();
end

function model.expire()
    if not retention.expired(model.config) then return; end
    model.stopTimer();
    for _,key in ipairs(tracker.order) do model.session[key]=emptySession(); end
    model.config.lastAction=nil;
    model.save();
end

function model.setRetention(mode,hours)
    local c=model.config;
    retention.set(c,mode,hours);
    model.expire();
    model.save();
end
function model.cap(key,zone)
    local c=model.config;
    local caps=c.caps[key][zone];
    local level=levelKey(c.levels[key]);
    if caps and caps[level] then
        local state=c.fatigue[key][zone];
        return caps[level],state and state.pendingCaps and state.pendingCaps[level] or false;
    end
    return startingCap(key,zone,c.levels[key]);
end
function model.setCap(key,zone,value)
    local c=model.config;
    local state=c.fatigue[key][zone];
    local caps=zoneCaps(key,zone);
    local level=levelKey(c.levels[key]);
    if value<=0 then
        local used=state and state.used or 0;
        caps[level]=used>startingCap(key,zone,c.levels[key]) and used or nil;
    else
        caps[level]=math.max(math.floor(value),state and state.used or 0);
    end
    if state then
        state.pendingCaps=state.pendingCaps or T{};
        state.pendingCaps[level]=caps[level] and caps[level]>value or nil;
    end
    model.save();
end
function model.fatigue(key,zone)
    local c=model.config;
    local state=c.fatigue[key][zone];
    local used=state and state.used or 0;
    local capped=state and state.warning==c.levels[key];
    return used,capped,model.cap(key,zone);
end
model.refresh=prices.refresh;
function model.price(id)
    return prices.get(model.name(id));
end

-- The most recent tool use owns the clock. Browsing another activity only
-- changes which session is displayed.
function model.pauseTimer()
    if not startedAt then return; end
    local s=model.session[activeKey];
    s.elapsedMs=s.elapsedMs+math.max(0,ashita.time.clock().ms-startedAt);
    startedAt=nil;
end

-- Keep the retained table current for Ashita's pre-logout profile save.
function model.checkpoint()
    if startedAt and retention.keep(model.config) then
        local now=ashita.time.clock().ms;
        local s=model.session[activeKey];
        s.elapsedMs=s.elapsedMs+math.max(0,now-startedAt);
        startedAt=now;
        model.config.retained=model.session;
    end
end

function model.stopTimer(saveElapsed)
    local wasActive=activeKey;
    model.pauseTimer();
    activeKey=nil;
    if saveElapsed and wasActive and retention.keep(model.config) then model.save(); end
end

function model.resumeTimer()
    if activeKey and not startedAt and not model.session[activeKey].paused then startedAt=ashita.time.clock().ms; end
end

function model.startTimer(key)
    model.expire();
    model.config.lastAction=os.time();
    if key~=activeKey then
        model.stopTimer();
        activeKey=key;
    end
    model.resumeTimer();
    if retention.keep(model.config) then
        model.checkpoint();
        model.save();
    end
end

function model.timerRunning(key)
    return activeKey==key and startedAt~=nil;
end

function model.toggleTimer(key)
    if model.timerRunning(key) then
        model.session[key].paused=true;
        model.pauseTimer();
        if retention.keep(model.config) then model.save(); end
    else
        model.session[key].paused=nil;
        model.startTimer(key);
    end
end

local rateDisplay=require('utils/gph');
function model.stats(key)
    local s=model.session[key];
    local elapsed=s.elapsedMs;
    if key==activeKey and startedAt then
        elapsed=elapsed+math.max(0,ashita.time.clock().ms-startedAt);
    end
    local gross=0;
    for id,count in pairs(s.items) do
        gross=gross+count*(model.price(id) or 0);
    end
    local cost=s.broken*model.config.toolPrices[tracker.activities[key].tool];
    local net=gross-cost;
    local seconds=math.floor(elapsed/1000);
    local gph=rateDisplay.calculate(s,net,seconds);
    return seconds,gross,cost,net,gph;
end

local function addHistory(key,row)
    local list=model.config.history[key];
    if #list>=model.historyLimit then table.remove(list,1); end
    list[#list+1]=row;
    model.session[key].followHistory=true;
end

-- Misses and tool breaks can repeat the same warning. Only a subsequent
-- item roll (including one in a different zone) can change fatigue.
local function newWarning(list,zone)
    for i=#list,1,-1 do
        local row=list[i];
        if row.item or row.tooLow then break; end
        if row.fatigue and row.zone==zone then return false; end
    end
    return true;
end

local lastNode;
function model.leaveNode()
    lastNode=nil;
end

local function recordLifetime(a)
    local success=a.outcome=='success';
    -- Empty replies can also accompany a Too low result. A timeout alone is inconclusive.
    local miss=a.matched and a.item==0 and a.outcome~='tooLow';
    local broken=a.broken or (miss and a.flag==1);
    -- Count consecutive confirmed trades at one point as a single visit.
    local newNode=false;
    if a.matched and a.target and a.target~=0 then
        newNode=not lastNode or lastNode.target~=a.target or lastNode.zone~=a.zone or lastNode.key~=a.key;
        if newNode then lastNode={target=a.target,zone=a.zone,key=a.key}; end
    end
    if not (success or miss or broken or newNode) then return false; end
    local zones=model.config.lifetime[a.key];
    local totals=zones[a.zone] or T{items=T{},misses=0,broken=0};
    zones[a.zone]=totals;
    if newNode then totals.nodes=(totals.nodes or 0)+1; end
    if success then totals.items[a.item]=(totals.items[a.item] or 0)+1; end
    if miss then totals.misses=totals.misses+1; end
    if broken then totals.broken=totals.broken+1; end
    return true;
end

function model.record(a)
    if not a.key or a.outcome=='conflict' then return; end
    local c,s=model.config,model.session[a.key];
    c.lastAction=a.actionTime or os.time();
    local changed=recordLifetime(a) or retention.keep(c);
    local find=a.outcome=='lost' or a.outcome=='success';
    if find then
        local lost=a.outcome=='lost';
        s.lastItem,s.lastLost,s.scrollTo=a.item,lost,a.item;
        if lost then
            s.lost[a.item]=(s.lost[a.item] or 0)+1;
        else
            s.total=s.total+1;
            s.items[a.item]=(s.items[a.item] or 0)+1;
            prices.observe(model.name(a.item),'helm');
            c.catalog[a.item]=true;
        end
        addHistory(a.key,T{item=a.item,zone=a.zone,lost=lost or nil,standard=not c.horizon or nil});
    elseif a.outcome=='tooLow' then
        addHistory(a.key,T{tooLow=true,zone=a.zone,standard=not c.horizon or nil});
    end
    if find or a.outcome=='tooLow' then
        changed=true;
        if c.horizon then
            advance(c.fatigue[a.key],a.zone);
            local state=c.fatigue[a.key][a.zone];
            -- Learn at the resulting skill level if this find also raised it.
            local skill=math.max(c.levels[a.key],a.level or 0);
            local level=levelKey(skill);
            local caps=zoneCaps(a.key,a.zone);
            if state.used>(caps[level] or startingCap(a.key,a.zone,skill)) then
                caps[level]=state.used;
                state.pendingCaps=state.pendingCaps or T{};
                state.pendingCaps[level]=true;
            end
            if state.tracked>=model.baseCap and not a.fatigue then
                state.highs=state.highs or T{};
                if state.tracked>(state.highs[level] or 0)
                    and logCap(a.key,a.zone,level,state.tracked,'lower_bound') then
                    state.highs[level]=state.tracked;
                end
            end
        end
    end
    if a.broken then
        s.broken=s.broken+1;
        addHistory(a.key,T{broken=true,zone=a.zone});
    end
    if a.level then
        addHistory(a.key,T{level=a.level,zone=a.zone});
        if c.horizon then c.levels[a.key]=math.max(a.level,c.levels[a.key]); end
        changed=true;
    end
    if a.fatigue and newWarning(c.history[a.key],a.zone) then
        addHistory(a.key,T{zone=a.zone,fatigue=true});
        changed=true;
    end
    if c.horizon and a.fatigue then
        local zones=c.fatigue[a.key];
        local state=zones[a.zone] or T{used=0};
        local level=levelKey(c.levels[a.key]);
        local cap=model.cap(a.key,a.zone);
        if state.warning~=c.levels[a.key] then
            -- An early cap accounts for missing activity in this zone. Correct
            -- other estimates once, without inventing finds in the evidence log.
            local missing=math.max(0,cap-state.used);
            if missing>0 then
                for id,other in pairs(zones) do
                    if id~=a.zone then
                        other.used=math.max(0,other.used-missing);
                        other.warning=nil;
                    end
                end
            end
            logCap(a.key,a.zone,level,state.tracked or 0,'fatigue_warning');
            -- A warning can corroborate a limit only when actual finds reached it.
            if state.tracked==cap then
                zoneCaps(a.key,a.zone)[level]=cap;
                if state.pendingCaps then state.pendingCaps[level]=nil; end
            end
        end
        state.warning=c.levels[a.key];
        -- Never erase finds above the base estimate when a higher-level cap is unknown.
        state.used=math.max(cap,state.used);
        zones[a.zone]=state;
        changed=true;
    end
    if changed then model.save(); end
end

return model;

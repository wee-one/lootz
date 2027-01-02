local prices=require('utils/itemprices');
local retention=require('utils/retention');
local rates=require('utils/gph');
local model={};
local started;
local historyLimit=1000;

function model.now() return ashita.time.clock().ms/1000; end
local function config() return global.session.crafting; end

local function empty()
    return T{seconds=0, HQ=0, NQ=0, Break=0, items=T{}, costs=T{}};
end

local function bind()
    config().retained=retention.keep(config()) and model.session or nil;
end

function model.load()
    local c=config();
    -- Migrate old history before an expired session is discarded.
    local legacy=c.retained and c.retained.history;
    if legacy then
        if #c.history==0 then c.history=legacy; end
        c.retained.history=nil;
    end
    while #c.history>historyLimit do table.remove(c.history,1); end
    if not retention.keep(c) or retention.expired(c) then c.retained,c.lastAction=nil,nil; end
    model.session=c.retained or empty();
    started,model.visible,model.active,model.follow=nil,false,nil,nil;
    bind();
    if legacy then global.save(); end
end
model.load();

function model.craftsRemaining(row,inventory)
    local required=row.output and row.inputs or row.requirements;
    if not inventory.ready or not required or #required<2 then return nil; end
    local remaining=math.huge;
    for _,item in ipairs(required) do
        remaining=math.min(remaining,math.floor((inventory.totals[item.id] or 0)/item.count));
    end
    return remaining;
end

function model.lastResult()
    local s=model.session;
    if s.HQ+s.NQ+s.Break+(s.Unknown or 0)>0 then
        local history=config().history;
        return history[#history];
    end
end

function model.clear()
    model.session=empty();
    started=model.active and model.now() or nil;
    config().lastAction=started and os.time() or nil;
    bind();
    global.save();
end

function model.update()
    local now=model.now();
    if model.active and now-model.active.start>45 then model.active=nil; end
    if retention.expired(config()) then
        model.clear();
    elseif started then
        model.session.seconds=model.session.seconds+math.max(0,now-started);
        started=now;
    end
end

function model.saveRetention()
    model.update();
    bind();
    global.save();
end

function model.running() return started~=nil; end

function model.toggleTimer()
    model.update();
    model.session.paused=started~=nil;
    if started then started=nil; else started=model.now(); end
    config().lastAction=os.time();
    model.saveRetention();
end

function model.close()
    model.update();
    started,model.visible=nil,false;
    if retention.keep(config()) then global.save(); end
end

function model.begin(craft)
    model.update();
    model.active=craft;
    if config().autoShow~=false then model.visible=true; end
    if not model.session.paused then started=started or craft.start; end
    config().lastAction=os.time();
end

local function add(list,item)
    local key=item.name:lower();
    local entry=list[key] or T{id=item.id,name=item.name,count=0};
    entry.count=entry.count+item.count;
    list[key]=entry;
    prices.observe(item.name,'crafting');
end

function model.recordSkill(row,gain)
    row.gains=row.gains or T{};
    gain.index=gain.index or #row.gains+1;
    row.gains[gain.index]=gain.label;
    if row==model.active then return; end
    model.follow=true;
end

function model.finish(row)
    local s=model.session;
    model.active=nil;
    s[row.outcome]=(s[row.outcome] or 0)+1;
    if row.output then
        local item=row.output;
        add(s.items,item);
        s.latest=item.id;
        tools.addObtainHistory(item.name,'crafting',nil,item.id,item.count);
    end
    for _,item in ipairs(row.inputs) do add(s.costs,item); end
    local history=config().history;
    history[#history+1]=row;
    if #history>historyLimit then table.remove(history,1); end
    model.follow=true;
    config().lastAction=os.time();
    model.saveRetention();
end

function model.value(item)
    local unit=prices.get(item.name,'crafting');
    return unit and unit*item.count;
end

local function total(list)
    local amount,missing=0,false;
    for _,item in pairs(list) do
        local value=model.value(item);
        amount=amount+(value or 0);
        if not value then missing=true; end
    end
    return amount,missing;
end

function model.stats()
    prices.refresh();
    local s=model.session;
    local gross,a=total(s.items);
    local cost,b=total(s.costs);
    return gross,cost,rates.display(s,rates.calculate(s,gross-cost,s.seconds)),a or b;
end

return model;

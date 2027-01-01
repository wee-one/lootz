local data = require('fishing/data');
local prices = require('utils/itemprices');
local model = {visible=false};
local retention=require('utils/retention');
local started;
local function now() return ashita.time.clock().ms / 1000; end

local function empty()
    return T{casts=0, landed=0, items=T{}, count=0, misses=0, seconds=0};
end

local function bind(c)
    c.retained=retention.keep(c) and model.session or nil;
end

function model.load()
    local c=data.config();
    started,model.visible=nil,false;
    if not retention.keep(c) or retention.expired(c) then c.retained,c.lastAction=nil,nil; end
    model.session=c.retained or empty();
    model.session.scrollTo,model.session.followHistory=nil,nil;
    bind(c);
end
model.load();

function model.clear(casting)
    local c=data.config();
    model.session=empty();
    if casting then model.session.casts=1; end
    if started then started=now(); end
    c.lastAction=started and os.time() or nil;
    bind(c);
    global.save();
end

function model.update()
    local c=data.config();
    if retention.expired(c) then
        started=nil;
        model.clear();
    elseif started then
        local t=now();
        model.session.seconds=model.session.seconds+math.max(0,t-started);
        started=t;
    end
end

function model.saveRetention()
    model.update();
    bind(data.config());
    global.save();
end

function model.elapsed()
    return model.session.seconds + (started and math.max(0,now()-started) or 0);
end

function model.toggleTimer()
    if started then
        model.session.seconds=model.elapsed();
        started=nil;
        model.session.paused=true;
    else
        started=now();
        model.session.paused=false;
    end
    data.config().lastAction=os.time();
    model.saveRetention();
end

function model.timerRunning()
    return started~=nil;
end

function model.close()
    local running=started;
    model.session.seconds = model.elapsed();
    started,model.visible = nil,false;
    -- Profile changes can bind the new settings before the old cast closes.
    if running and data.config().retained==model.session then global.save(); end
end

-- A new cast resumes automatic timing unless the player manually paused it.
function model.cast()
    model.update();
    data.config().lastAction=os.time();
    model.visible = true;
    if not model.session.paused then started = started or now(); end
    model.session.casts = model.session.casts+1;
    if retention.keep(data.config()) then global.save(); end
end

function model.record(name,count,outcome,hq,id,cast)
    data.config().lastAction=os.time();
    local s = model.session;
    if name then
        local key = name:lower();
        s.items[key] = (s.items[key] or 0)+count;
        s.landed,s.count = s.landed+1,s.count+count;
        s.last,s.scrollTo = key,key;
        local item = hq and 'HQ '..name or name;
        tools.addObtainHistory(item,'fishing',nil,id,count);
        session.itemArrow = const.colors.white;
        session.stealArrow,session.gilArrow = const.colors.dim,const.colors.dim;
    else
        s.misses = s.misses+1;
        session.itemArrow = const.colors.dim;
    end
    data.record(name,count,outcome,hq,id,cast);
    s.followHistory = true;
end

local skillGain=require('utils/skillgain');
function model.recordSkill(cast,basic)
    local c=data.config();
    local level=tonumber(c.level);
    if not level and basic.message==38 then
        local ok,value=pcall(function()
            local player=AshitaCore:GetMemoryManager():GetPlayer();
            local skill=player.GetCraftSkill and player:GetCraftSkill(0) or player:GetCraftSkills().Fishing;
            return skill:GetSkill();
        end);
        if ok then level=value; end
    end
    local current,gain,paired=skillGain(level,basic,cast.skillGain);
    cast.skillGain=nil;
    if not paired then cast.skillGain=gain; end
    if not current then return; end
    c.level=current;
    if gain.row then
        gain.row.outcome=gain.label;
        global.save();
    else
        data.record(nil,0,gain.label);
        gain.row=c.history[#c.history];
    end
    model.session.followHistory=true;
end

local rateDisplay=require('utils/gph');
function model.stats()
    prices.refresh();
    local elapsed,gross = model.elapsed(),0;
    for key,count in pairs(model.session.items) do
        gross = gross + (prices.get(key, 'fishing') or 0)*count;
    end
    return math.floor(elapsed),gross,rateDisplay.calculate(model.session,gross,elapsed) or 0;
end

return model;

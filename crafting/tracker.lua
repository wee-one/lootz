local model=require('crafting/model');
local tracker={};
local skillGain=require('utils/skillgain');
local skillMessages={};
local pending,levels,recent;
local names={[48]='Fishing',[49]='Woodworking',[50]='Smithing',[51]='Goldsmithing',[52]='Clothcraft',
    [53]='Leathercraft',[54]='Bonecraft',[55]='Alchemy',[56]='Cooking',[57]='Synergy',[58]='Riding'};
local predictions={[0]='Normal Quality',[1]='Break',[2]='High Quality',
    [3]='High Quality',[4]='High Quality'};

function tracker.reset()
    skillMessages={};
    pending,levels,model.active,recent=nil,nil,nil,nil;
end

local function memoryLevel(id)
    local player=AshitaCore:GetMemoryManager():GetPlayer();
    local skill=player.GetCraftSkill and player:GetCraftSkill(id-48) or player:GetCraftSkills()[names[id]];
    return skill:GetSkill();
end

tracker.names=names;

function tracker.skillLevel(id)
    local saved=global.session.crafting.levels[names[id]];
    if saved then return saved; end
    local ok,level=pcall(memoryLevel,id);
    if ok and level then return level; end
    local slot=levels and levels[id-48];
    return slot and slot.level;
end

local function skillLabel(id)
    local level=tracker.skillLevel(id);
    return names[id]..(level and (' (%.1f)'):format(level) or '');
end

local function item(id,count)
    local resource=AshitaCore:GetResourceManager():GetItemById(id);
    return T{id=id,name=resource and resource.Name[1] or 'Item #'..id,count=count};
end

local function consume(inputs,id)
    if not id or id==0 then return; end
    for _,entry in ipairs(inputs) do
        if entry.id==id then entry.count=entry.count+1; return; end
    end
    inputs[#inputs+1]=item(id,1);
end

function tracker.packetOut(e)
    if e.id~=packets.outbound.startSynth.id then return; end
    local data=e.data_modified or e.data;
    if not data or #data<26 then return; end
    pending={time=model.now(),crystal=struct.unpack('H',data,7),ingredients={}};
    for i=1,math.min(8,data:byte(10)) do
        pending.ingredients[i]=struct.unpack('H',data,9+2*i);
    end
end

local function animation(data)
    local a=packets.inbound.synthAnimation.parse(data);
    local party=AshitaCore:GetMemoryManager():GetParty();
    if a.player==0 or a.player~=party:GetMemberServerId(0) or not predictions[a.param] then return; end
    local now=model.now();
    local recipe=pending and now-pending.time<5 and pending or nil;
    pending=nil;
    recent=nil;
    skillMessages={};
    model.begin({start=now,recipe=recipe,param=a.param,prediction=predictions[a.param]});
end

-- Skill messages can arrive on either side of the result, including on breaks.
local function skillMessage(data)
    local basic=packets.inbound.basic.parse(data);
    local id=basic.param;
    if id<49 or id>56 or basic.value<=0 or (basic.message~=38 and basic.message~=53) then return; end
    local player=AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0);
    if not player or player==0 or basic.target~=player then return; end
    local saved=global.session.crafting.levels;
    local level,gain,paired=skillGain(tracker.skillLevel(id),basic,skillMessages[id]);
    skillMessages[id]=nil;
    if not paired then skillMessages[id]=gain; end
    if level then saved[names[id]]=level; end
    local row=model.active;
    if not row and recent and model.now()-recent.time<=10 then
        if model.lastResult()==recent.row then row=recent.row; end
    end
    if row and row.skills then
        for i,label in ipairs(row.skills) do
            if label:match('^[^ ]+')==names[id] then row.skills[i]=skillLabel(id); end
        end
    end
    if row and gain.label then model.recordSkill(row,gain); end
    global.save();
end

local function finish(data)
    local active=model.active;
    local result=packets.inbound.synthResultPlayer.parse(data);
    local success=result.result==0 and result.item>0 and result.count>0;
    local row=T{inputs=T{},skills=T{},outcome='Break',gains=active and active.gains};
    if success then
        row.output=item(result.item,result.count);
        if active and active.param>=2 then row.outcome='HQ';
        elseif active and active.param==0 then row.outcome='NQ';
        else row.outcome='Unknown'; end
    end
    for _,slot in ipairs(result.skill) do
        local id=slot.skillId;
        if names[id] then
            row.skills[#row.skills+1]=skillLabel(id);
        end
    end
    local recipe=active and active.recipe;
    if recipe and result.crystal~=0 and recipe.crystal~=result.crystal then recipe=nil; end
    consume(row.inputs,result.crystal~=0 and result.crystal or recipe and recipe.crystal);
    if not success then
        for _,id in ipairs(result.lost) do consume(row.inputs,id); end
        -- A break may spare ingredients that are still required for the next craft.
        if recipe then
            row.requirements=T{};
            consume(row.requirements,recipe.crystal);
            for _,id in ipairs(recipe.ingredients) do consume(row.requirements,id); end
        end
    elseif recipe then
        for _,id in ipairs(recipe.ingredients) do consume(row.inputs,id); end
    elseif #data>=52 then
        -- The result echoes the ingredients after the crystal.
        for i=0,7 do consume(row.inputs,struct.unpack('H',data,37+i*2)); end
    end
    model.finish(row);
    recent={row=row,time=model.now()};
end

function tracker.packetIn(e)
    local incoming=packets.inbound;
    local data=e.data_modified or e.data;
    if e.id==incoming.zoneIn.id then tracker.reset(); model.close();
    elseif data and e.id==incoming.basic.id and not e.injected and #data>=26 then skillMessage(data);
    elseif data and e.id==incoming.charSkills.id and #data>=244 then
        levels=incoming.charSkills.parse(data).craftSkills;
    elseif data and e.id==incoming.synthAnimation.id and #data>=14 then animation(data);
    elseif data and e.id==incoming.synthResultPlayer.id and #data>=36 then finish(data); end
end

return tracker;

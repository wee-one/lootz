-- Independent observers for the HUD and the optional attempt recorder.
local inventory = require('core/inventory');
local tracker = {};
tracker.order = {'harvesting','excavation','logging','mining'};
tracker.activities = {
    harvesting={title='Harvesting', tool=1020, name='Sickle', point='Harvesting Point'},
    excavation={title='Excavation', tool=605, name='Pickaxe', point='Excavation Point'},
    logging={title='Logging', tool=1021, name='Hatchet', point='Logging Point'},
    mining={title='Mining', tool=605, name='Pickaxe', point='Mining Point'},
};

local function clock() return ashita.time.clock().ms; end
local function word(data,i)
    local a,b=data:byte(i+1,i+2);
    return a+b*256;
end
local function uint(data,i) return word(data,i)+65536*word(data,i+2); end
local function target(id,index)
    local entities=AshitaCore:GetMemoryManager():GetEntity();
    if not entities or index>=0x900 then return; end
    local current=entities:GetServerId(index);
    if not current or current==0 then return; end
    if current~=id then return 'mismatch'; end
    local name=entities:GetName(index);
    return name and name:gsub('%z.*$',''):match('^%s*(.-)%s*$');
end
local function activity(tool,name)
    for key,v in pairs(tracker.activities) do
        if tool==v.tool and (name==v.point or (not name and tool~=605)) then return key; end
    end
end

function tracker.new(hooks)
    local pending;
    local function finish(reason)
        local a=pending;
        pending=nil;
        if not a then return; end
        a.reason=reason;
        a.outcome='unresolved';
        if a.conflict then a.outcome='conflict';
        elseif a.key and a.matched and a.gain then
            a.outcome='success';
            a.broken=a.flag==1;
        -- Full-bag misses carry the same third parameter but no item ID.
        -- A confirmed stack gain above always takes precedence.
        elseif a.key and a.matched and a.free==0 and a.fullFlag==1
            and a.item>0 and a.item<65535 and a.item~=a.tool
            and inventory.ready and (inventory.totals[a.item] or 0)==a.before then
            a.outcome='lost';
            a.broken=a.flag==1 or (a.breakText and a.toolLost);
        elseif a.tooLow and a.matched and a.item==0 then
            a.outcome='tooLow';
            a.broken=a.flag==1 or (a.breakText and a.toolLost);
        elseif a.key and a.breakText and a.toolLost then
            a.outcome='break';
            a.broken=true;
        elseif a.key and a.fatigue then
            a.outcome='fatigue';
        end
        hooks.finish(a);
    end
    local function update()
        if pending and clock()>=pending.deadline then finish('settled'); end
    end
    local function observe(a,kind,e)
        if hooks.observe then hooks.observe(a,clock()-a.ms,kind,e); end
    end
    local function packetOut(e)
        update();
        if e.id~=0x036 or e.blocked or not inventory.ready then return; end
        local data=e.data_modified or e.data;
        if math.min(e.size or #data,#data)<61 then return; end
        if not e.injected then finish('next trade'); end
        if data:byte(61)~=1 or uint(data,8)~=1 then return; end
        local stack=inventory.slots[data:byte(49)];
        if not stack or (stack.id~=605 and stack.id~=1020 and stack.id~=1021) then return; end
        local id,index=uint(data,4),word(data,58);
        if id==0 then return; end
        local name=target(id,index);
        local key=activity(stack.id,name);
        if not key and name then return; end
        -- A tool macro can open the HUD without creating a second observation.
        if e.injected then
            if key and hooks.start then hooks.start({key=key}); end
            return;
        end
        local party=AshitaCore:GetMemoryManager():GetParty();
        local now=clock();
        local a={ms=now,deadline=now+5000,key=key,point=name,target=id,index=index,
            tool=stack.id,tools=inventory.totals[stack.id] or 0,free=inventory.freeSlots(),
            zone=party:GetMemberZone(0),player=party:GetMemberServerId(0)};
        pending=a;
        observe(a,'OUT',e);
        if key and hooks.start then hooks.start(a); end
    end
    local function packetIn(e)
        if not pending then return; end
        if e.id==0x00A or e.id==0x00B then finish('zone'); return; end
        update();
        local a=pending;
        if not a then return; end
        observe(a,'IN',e);
        if e.blocked or e.injected then return; end
        local data=e.data;
        if e.id==0x03A and a.key=='logging' and (e.size or #data)==20 and #data>=20 then
            -- Rotting Timber can precede the point result. Confirm both at settlement.
            if uint(data,4)==a.player and uint(data,8)==a.target and word(data,14)==a.index
                and word(data,16)==26 and word(data,18)==5 then
                a.tooLow=true;
            end
        elseif e.id==0x034 and math.min(e.size or #data,#data)>=46 then
            local id,index=uint(data,4),word(data,40);
            if id~=a.target or index~=a.index or word(data,42)~=a.zone then
                if not a.gain then a.conflict=true; end
                return;
            end
            local name=target(id,index) or a.point;
            local key=activity(a.tool,name);
            local item,flag,fullFlag=uint(data,8),uint(data,12),uint(data,16);
            if not key or (a.key and key~=a.key)
                or (a.matched and (item~=a.item or flag~=a.flag or fullFlag~=a.fullFlag)) then
                a.conflict=true;
                return;
            end
            if a.matched then return; end
            local discovered=not a.key;
            a.key,a.point,a.item,a.flag,a.matched=key,name,item,flag,true;
            a.fullFlag=fullFlag;
            -- All observed HELM results precede the inventory gain. Ignore any
            -- unrelated gain that happened between the trade and the response.
            a.before=inventory.totals[item] or 0;
            if discovered and hooks.start then hooks.start(a); end
            a.resultMs=clock();
            a.deadline=a.resultMs+1200;
        elseif e.id==0x01D and inventory.ready then
            -- Check the settled bag total, not the temporary gain during a sort.
            a.toolLost=(inventory.totals[a.tool] or 0)==a.tools-1;
            if a.matched and a.item>0 and a.item<=65535 and a.item~=a.tool
                and clock()-a.resultMs<=100 then
                a.gain=(inventory.totals[a.item] or 0)-a.before==1;
            end
        end
    end
    local function textIn(e)
        update();
        local a=pending;
        if not a then return; end
        local mode=e.mode and e.mode%256;
        if mode and (mode<=15 or mode==26 or mode==27) then return; end
        local line=(e.message or ''):gsub('[^ -~]',''):sub(1,320);
        local lower=line:lower();
        local fatigue=lower:find('you sense there is little more to be gained from this area',1,true)
            or lower:find('finding much more here',1,true) or lower:find('find much more here',1,true);
        local skill=lower:find('skill',1,true) or lower:find('level',1,true);
        if fatigue or skill or lower:find('break') or lower:find('harvest') or lower:find('dig up')
            or lower:find('cut off') or lower:find('inventory') or lower:find('nothing')
            or lower:find('unable') or lower:find('cannot') or lower:find('point')
            or lower:find('rotting',1,true) or lower:find('falls apart',1,true)
            or mode==151 or mode==121 or mode==122 then
            observe(a,fatigue and 'FATIGUE' or skill and 'SKILL' or 'TEXT',e);
        end
        if e.injected or not a.key then return; end
        if fatigue then a.fatigue=true; end
        local info=tracker.activities[a.key];
        if lower:find('your '..info.name:lower()..' breaks',1,true) then a.breakText=true; end
        -- Never infer a level from a delta or from another character's skill.
        -- The game calls the Excavation skill 'excavating'.
        if a.key=='excavation' then lower=lower:gsub('your excavating ','your excavation '); end
        local increase=lower:match('your '..a.key..' skill has increased (.+)')
            or lower:match('your '..a.key..' skill increases (.+)')
            or lower:match('your '..a.key..' level increases (.+)');
        if increase then
            local result=increase:match('to%s+(%d+%.%d+)') or increase:match('to%s+(%d+)');
            local level=tonumber(result);
            if level and level<=100 then a.level=level; end
        end
    end
    return {packetIn=packetIn,packetOut=packetOut,textIn=textIn,update=update,finish=finish};
end
return tracker;

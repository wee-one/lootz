local colors = const.colors;
local model = require('fishing/model');
local packets = require('utils/packets');
local tracker = {};

local function reset()
    tracker.cast = {onHook='', feeling='', hookColor=colors.white, feelingColor=colors.white};
end
reset();

function tracker.zone()
    reset();
    model.close();
end

local function equippedId(inv,slot)
    local equipped=inv and inv.GetEquippedItem and inv:GetEquippedItem(slot);
    local index=equipped and equipped.Index or 0;
    if index%256==0 then return; end
    local item=inv:GetContainerItem(math.floor(index/256)%256,index%256);
    if item and item.Id and item.Id>0 and item.Id<65535 then return item.Id; end
end

function tracker.packetOut(e)
    if e.id ~= 0x01A or e.blocked then return; end
    local data = e.data_modified or e.data;
    if not data or math.min(e.size or #data,#data) < 12 or struct.unpack('H',data,11) ~= 0x0E then return; end
    reset();
    model.cast();
    local memory=AshitaCore:GetMemoryManager();
    local inv=memory.GetInventory and memory:GetInventory();
    local c=tracker.cast;
    c.zone=memory:GetParty():GetMemberZone(0);
    c.rodId=equippedId(inv,2);
    c.baitId=equippedId(inv,3);
    c.number = model.session.casts;
    tracker.cast.changes = {};
    tracker.cast.onHook = 'Waiting';
    tracker.cast.visible = true;
end

local function officialName(item)
    local names = item and item.Name;
    local name = type(names)=='string' and names or names and (names[1] or names[0]);
    if name and name~='' then return name; end
end

local function recordCatch(c)
    local fish = c.pending;
    if not fish then return; end
    -- Unrecognized layouts need a matching gain on either side of the packet.
    if not fish.verified and c.changes[fish.fishId] ~= fish.count then return; end
    local item = AshitaCore:GetResourceManager():GetItemById(fish.fishId);
    local name = officialName(item);
    if not name then return; end
    if c.identificationSeen then c.identified=name; end
    c.finished,c.pending = true,nil;
    c.item,c.count,c.id = name,fish.count,fish.fishId;
    model.record(name,fish.count,'Caught',c.hq,fish.fishId,c);
    c.hq = false;
end

local function skillUpdate(e)
    if not e.data or math.min(e.size or #e.data,#e.data)<26 then return; end
    local basic=packets.inbound.basic.parse(e.data);
    if basic.param~=48 or basic.value<=0 or (basic.message~=38 and basic.message~=53) then return; end
    local player=AshitaCore:GetMemoryManager():GetParty():GetMemberServerId(0);
    if not player or player==0 or basic.target~=player then return; end
    if basic.message==38 then
        model.recordSkill(('Fishing skill +%.1f'):format(basic.value/10));
    else
        model.recordSkill(('Fishing skill reached level %d'):format(basic.value));
    end
end

function tracker.packetIn(e, changes)
    if e.id == 0x00A or e.id == 0x00B then
        tracker.zone();
        return;
    elseif e.id==0x029 then
        -- Gains can arrive after the cast finishes and chat formatters can
        -- block the original. Ignore injected copies, not the blocked original.
        if not e.injected then skillUpdate(e); end
        return;
    elseif e.id == 0x037 and e.data and e.data:byte(49) == 0 then
        tracker.cast.visible = false;
    end
    local c = tracker.cast;
    if not c.number or c.finished or e.injected then return; end
    if changes then
        for id,delta in pairs(changes) do c.changes[id]=(c.changes[id] or 0)+delta; end
        recordCatch(c);
    end
    if e.id ~= 0x027 or c.finished or not e.data or math.min(e.size or #e.data,#e.data)<21 then return; end
    local fish = packets.inbound.fishCatch.parse(e.data);
    local party = AshitaCore:GetMemoryManager():GetParty();
    local player = party:GetMemberServerId(0);
    if not player or player==0 or fish.player~=player or fish.fishId==0 or fish.count==0 then return; end
    fish.verified=packets.inbound.fishCatch.matchesAngler(e.data,e.size,party:GetMemberName(0));
    c.pending=fish;
    recordCatch(c);
end

local function hook(c, label, color)
    c.onHook,c.hookColor,c.visible = label,color,true;
end

local function feeling(c, label, color)
    c.feeling,c.feelingColor,c.visible = label,color,true;
end

function tracker.textIn(e)
    if e.injected then return; end
    local line = (e.message or ''):gsub('[\030\031].', '');
    local c = tracker.cast;
    if c.number and not c.finished then
        local outcome;
        if line:find('You give up') then outcome='Gave up';
        elseif line:find('lost your catch') then outcome='Lost catch';
        elseif line:find('catch anything') then outcome='No bite';
        elseif line:find('line breaks') then outcome='Line broke'; end
        if outcome then
            c.finished,c.hq = true,false;
            model.record(nil,0,outcome,nil,nil,c);
            return;
        end
    end
    if line:find('caught the hook!!!') then hook(c,'Large Fish',colors.gray);
    elseif line:find('caught the hook!') then hook(c,'Small Fish',colors.gray);
    elseif line:find('verge of an epic catch') then
        hook(c,'HQ Large Fish',colors.gold);
        feeling(c,'Epic',colors.gold);
        c.hq = true;
    elseif line:find('pulling at your line') then hook(c,'Item',colors.gray);
    elseif line:find('clamps onto your line ferociously') then
        hook(c,'Monster!',colors.darkRed);
        c.monster = true;
        if c.number and not c.finished then
            c.finished = true;
            model.record(nil,0,'Monster',nil,nil,c);
        end
    end
    local identified = line:match("Your keen angler's senses tell you that this is the pull of an? (.-)!");
    if identified then
        c.identificationSeen=true;
        local resources=AshitaCore:GetResourceManager();
        local key=tools.removeUnit(identified);
        local item=resources:GetItemByName(key,0) or resources:GetItemByName(key,1);
        local name=c.item or officialName(item);
        if name then
            c.identified=name;
            hook(c,name,colors.gray);
            feeling(c,name,colors.green);
        end
    elseif line:find('good feeling about this one') then feeling(c,'Good',colors.green);
    elseif line:find('bad feeling about this one') then feeling(c,'Bad',colors.yellow);
    elseif line:find('terrible feeling about this one') then feeling(c,'Terrible',colors.red);
    elseif line:find("fairly sure you don't have enough skill to reel") then feeling(c,'Fairly Low Skill',colors.yellow);
    elseif line:find("positive you don't have enough skill to reel") then feeling(c,'Low Skill',colors.red); end
end

return tracker;

require('common');
local packets = require('utils/packets')

local tools = {};
local pGameMenu = ashita.memory.find('FFXiMain.dll', 0, "8B480C85C974??8B510885D274??3B05", 16, 0);
local poolSlots = {};
local tsTable = {}
local red = {1.0, 0.0, 0.0, 1.0};
local yellow = {1.0, 1.0, 0.4, 1.0};
local orange = {1.0, 0.6, 0.0, 1.0};
local white = {1.0, 1.0, 1.0, 1.0};
local green = {0.5, 1.0, 0.5, 1.0};
local darkOrange ={1.0, 0.4, 0.0, 1.0};
local briteYellow = {1.0, 1.0, 0.0, 1.0};
local blue = {0.4,0.7,0.9,1.0};
local gray = {1.0, 1.0, 1.0, 0.6};
local purple = {0.7,0.5,1.0,1.0};
local gold = {0.8,0.6,0.2,1.0};
local darkRed = {0.78, 0.349, 0.333, 1}
local obtainWindowMs = 2000;
local dropBatchStart;
local inv = AshitaCore:GetMemoryManager():GetInventory();
local res = AshitaCore:GetResourceManager();
local tempItems = {};

tools.gil = 0;
tools.lastGil = 0;
tools.prios = {};
tools.watchHistory = {};
tools.dropHistory = {}; -- dropHistory[item.name] = dropCount
tools.obtainHistory = {}; -- Item ID, or lowercase name for chat-only catches.
tools.dropList = {}; -- [index] = 'item.name' (used for sorting drop history by index)
tools.stolenHistory = {};
tools.sessionHistory = {};
tools.stolenList = {};
tools.lastStolen = '';
tools.stealAlert = false;
tools.farmAlert = false;
tools.obtainAlert = false;

tools.getBuffs = function()
	return AshitaCore:GetMemoryManager():GetPlayer():GetBuffs(); 
end;
tools.hideWindows = function()
	local player = GetPlayerEntity();
	if string.match(tools.GetMenuName(), 'map') or string.match(tools.GetMenuName(), 'fulllog') or (player == nil) then -- when zoning
		return true;
	end
	return false;
end;
tools.me = function()
	return AshitaCore:GetMemoryManager():GetParty():GetMemberName(0);
end;
tools.getColor = function(i)
	
	tools.chosenColor = gray;
	-- beast seals
	if (string.match(string.lower(i), "beastmen\'s seal") or 
	string.match(string.lower(i), "kindred\'s seal"))  or
	string.match(string.lower(i), " coffer key" ) or
	string.match(string.lower(i), " chest key" ) 
	then
		tools.chosenColor = green;
	end;
	-- dyna currency
	if (string.match(string.lower(i), "bronzepiece") or
		string.match(string.lower(i), "byne bill") or
		string.match(string.lower(i), "whiteshell") 
	) then
		tools.chosenColor = purple;
	end;
	-- hundred currency (dynamis)
	if (string.match(string.lower(i), "100 byne bill") or
		string.match(string.lower(i), "one hundred") or
		string.match(string.lower(i), " silverpiece") or
		string.match(string.lower(i), " jadeshell") 
	) then
		tools.chosenColor = gold;
	end;
	

	-- dynamis armor
	if (string.match(string.lower(i), "minuet") or
		string.match(string.lower(i), "earring") or
		string.match(string.lower(i), "wyrm horn") or
		string.match(string.lower(i), "wyrm beard") or
		string.match(string.lower(i), "wyrm finger") or
		string.match(string.lower(i), "wyrm tongue") or
		string.match(string.lower(i), "testimony")
	) then
		tools.chosenColor = gray;
	elseif 
		(string.match(string.lower(i), "warrior\'s") or
		string.match(string.lower(i), "melee") or
		string.match(string.lower(i), "cleric\'s") or
		string.match(string.lower(i), "sorcerer\'s") or
		string.match(string.lower(i), "duelist\'s") or
		string.match(string.lower(i), "assassin\'s") or
		string.match(string.lower(i), "valor") or
		string.match(string.lower(i), "abyss") or
		string.match(string.lower(i), "monster") or
		string.match(string.lower(i), "bard\'s") or
		string.match(string.lower(i), "scout\'s") or
		string.match(string.lower(i), "sao.") or
		string.match(string.lower(i), "saotome") or
		string.match(string.lower(i), "koga") or
		string.match(string.lower(i), "wyrm") or
		string.match(string.lower(i), "summoner\'s") or
		string.match(string.lower(i), "mirage") or
		string.match(string.lower(i), "pantin") or
		string.match(string.lower(i), "commodore") or
		string.match(string.lower(i), "comm.") or
		string.match(string.lower(i), "etoile") or
		string.match(string.lower(i), "argute") or
		string.match(string.lower(i), "bagua") or
		string.match(string.lower(i), "fathark") or
		string.match(string.lower(i), " %-1") 
	) then
		tools.chosenColor = blue;
		if tools.prios[i] == nil then
			tools.prios[i] = 1;
		end;
	end;
	
	-- tav gear
	if (string.match(string.lower(i), "hydra") or
	string.match(string.lower(i), "dream")
	) then
		tools.chosenColor = darkRed;
		if tools.prios[i] == nil then
			tools.prios[i] = 1;
		end;
	end;

	-- user defined highlight
	if tools.checkFarm(i) then
		tools.chosenColor = darkOrange;
	end;
	return tools.chosenColor;
end;

tools.dump = function(o)
	if type(o) == 'userdata' then
		return tools.dump(getmetatable(o))
	end
	if type(o) == 'table' then
		local s = '{ '
		for k, v in pairs(o) do
			if type(k) ~= 'number' then
				k = '"' .. k .. '"'
			end
			s = s .. '[' .. k .. '] = ' .. tools.dump(v) .. ','
		end
		return s .. '} '
	else
		return tostring(o)
	end
end

tools.compare = function(a, b)
	local first, second = a.item.DropTime or 0, b.item.DropTime or 0;
	if first == second then
		return a.item.ItemId < b.item.ItemId
	else
		return first < second
	end
end
tools.caseInsComapre = function(a,b)
	return string.lower(a) < string.lower(b)
end;
tools.getLen = function(table)
	local cnt = 0
	for _ in pairs(table) do
		cnt = cnt + 1
	end
	return cnt
end

local obtainSequence = 0;
local batchDrops = {};

function tools.resetPoolHistory()
    tools.dropHistory,tools.dropList={}, {};
    for _,slot in pairs(poolSlots) do slot.history=tools.dropHistory; end
end

function tools.resetSession(characterChanged)
    tools.sessionHistory = {};
    tools.gil, tools.lastGil, tools.gilBatch = 0, 0, nil;
    tools.prios = {};
    tools.obtainHistory,tools.watchHistory={}, {};
    for _,slot in pairs(poolSlots) do slot.watch=tools.watchHistory; end
    tools.stolenHistory, tools.stolenList = {}, {};
    tools.lastStolen = '';
    tools.scrollObtained, tools.scrollStolen = nil, nil;
    tools.stealAlert, tools.farmAlert, tools.obtainAlert = false, false, false;
    dropBatchStart, obtainSequence = nil, 0;
    batchDrops = {};
    if characterChanged then poolSlots, tsTable = {}, {}; end
end
-- Anchor the interval to the first award so a stream cannot extend it.
local function nextBatch(source)
    local now = ashita.time.clock().ms;
    if source ~= 'drops' or not dropBatchStart or now - dropBatchStart > obtainWindowMs then
        obtainSequence = obtainSequence + 1;
        batchDrops = {};
        dropBatchStart = source == 'drops' and now or nil;
    end
    return obtainSequence;
end

local function recordSession(source,name,id,count,previous,activity)
    local list=tools.sessionHistory;
    local party=AshitaCore:GetMemoryManager():GetParty();
    local zone=party and party:GetMemberZone(0);
    local key=id or name:lower();
    if source=='drops' then
        local prior=batchDrops[key];
        if prior and prior.zone==zone then
            for i=#list,1,-1 do
                if list[i]==prior then
                    count=count+prior.count;
                    table.remove(list,i);
                    break;
                end
            end
        end
    end
    -- Digging can identify the actual item after the initial award.
    if previous then
        for i=#list,1,-1 do
            local row=list[i];
            if row.source==source and row.id==previous then
                row.name,row.id=name,id;
                return;
            end
        end
    end
    if #list>=1000 then table.remove(list,1); end
    local row={source=source,name=name,id=id,count=count,zone=zone,activity=activity};
    list[#list+1]=row;
    if source=='drops' then batchDrops[key]=row; end
end

function tools.addGil(amount,source,monster)
    if tools.activity then tools.activity(); end
    recordSession(source or 'gil','Gil',65535,amount,nil,monster);
    local batch = nextBatch('drops');
    tools.lastGil = (tools.gilBatch == batch and tools.lastGil or 0) + amount;
    tools.gilBatch = batch;
    tools.gil = tools.gil + amount;
end

local function adjust(key, item, source, delta)
    local entry = tools.obtainHistory[key];
    if not entry then
        if delta < 0 then return; end
        entry = {name=item, counts={}, latest={}, recent={}};
        tools.obtainHistory[key] = entry;
    end
    local count = (entry.counts[source] or 0) + delta;
    entry.counts[source] = count > 0 and count or nil;
    if count <= 0 then
        entry.latest[source],entry.recent[source] = nil,nil;
    elseif delta > 0 then
        local batch = nextBatch(source);
        entry.recent[source] = (entry.latest[source] == batch and entry.recent[source] or 0) + delta;
        entry.latest[source] = batch;
    end
    if not next(entry.counts) then tools.obtainHistory[key] = nil; end
end
function tools.addObtainHistory(item, source, previous, id, quantity, activity)
    if tools.activity then tools.activity(); end
    source=source or 'drops';
    quantity=quantity or 1;
    local key = id or item:lower();
    if source == 'stolen' then
        tools.lastStolen = key;
        tools.scrollStolen = key;
        if not tools.stolenHistory[key] then
            table.insert(tools.stolenList, key);
            tools.stolenHistory[key] = {name=item, count=0};
        end
        local entry = tools.stolenHistory[key];
        entry.count = entry.count + 1;
    else
        if previous then adjust(previous, nil, source, -1); end
        adjust(key, item, source, quantity);
        local c=global.session;
        if source=='drops' or (source=='helm' and c.includeHelm) or (source=='digging' and c.includeDigging)
            or (source=='fishing' and c.includeFishing) or (source=='crafting' and c.includeCrafting) then
            tools.scrollObtained=key;
        end
    end
    -- adjust establishes the same batch used by the results gain indicator.
    recordSession(source,item,id,quantity,previous,activity);
    if tools.checkFarm(item) then
        tools.obtainAlert = true;
        tools.playSound('obtain');
    end
end

local function visibleTotal(values, combine)
    local c = global.session;
    return combine(values.drops or 0, c.includeDigging and values.digging or 0,
        c.includeHelm and values.helm or 0, c.includeFishing and values.fishing or 0,
        c.includeCrafting and values.crafting or 0);
end
local function sum(a,b,c,d,e) return a+b+c+d+e; end
function tools.sessionCount(entry)
    if not entry then return 0; end
    return visibleTotal(entry.counts,sum);
end
function tools.sessionLatest(entry)
    local batch = visibleTotal(entry.latest,math.max);
    for source, sequence in pairs(entry.latest) do
        if sequence == batch then return batch,entry.recent[source]; end
    end
end
function tools.matchesFarm(item, watch)
    return item:lower():find(watch:lower(), 1, true) ~= nil;
end

function tools.checkFarm(item)
    for _, watch in ipairs(global.session.farmTerms) do
        if watch.enabled and tools.matchesFarm(item, watch.name) then return true; end
    end
    return false;
end
tools.removeUnit = function(str)
	--ignore "xxx of" that belong here
	if string.find(string.lower(str), "tale of") or string.find(string.lower(str), "scroll of") or string.find(string.lower(str), "deed of") then return str end;
	if string.find(str, " of ") then
		local _, f = string.find(str, " of ");
		return string.sub(str,f+1,string.len(str));
	else	
		return str;
	end;
end
tools.getLastWord = function(str)
  -- The pattern "%S+$" matches one or more non-space characters at the end of the string.
  -- "%S" is a character class for non-space characters, and "$" anchors the match to the end.
  local lastWord = string.match(str, "%S+$")
  return lastWord
end;
tools.getTimeRemaining = function(item)
	if item ~= nil and item.item.DropTime ~= nil then
		local x = nil
		for k, v in pairs(tsTable) do
			if k == item.item.DropTime then
				x = v
			end
		end
		if x == nil then
			x = os.clock() + 299
			tsTable[item.item.DropTime] = x
		end
		return x - os.clock()
	else
		return -1
	end
end
tools.trim = function(s)

  return string.gsub(s, "^%s*(.-)%s*$", "%1")
end
tools.passAll = function(pool)
	for _, treasure in pairs(pool) do
		if (not( treasure.current.hasRolled or treasure.current.hasPassed)) then
			treasure.current.submitted = true;
			AshitaCore:GetPacketManager():AddOutgoingPacket(packets.outbound.treasurePass:make(treasure.slot))
		end
	end;
end;
tools.tableSearch= function(tbl, val)
	for k, v in pairs(tbl) do
        if string.lower(v) == string.lower(val) then
            return true 
        end
    end
	return false
end;
-- Save only slot identities, never references to the two count tables.
function tools.slotSnapshot()
    local slots={};
    for index,slot in pairs(poolSlots) do
        slots[index]={id=slot.id,stamp=slot.stamp};
    end
    return slots;
end

function tools.restoreSlots(slots,watch,history)
    poolSlots={};
    for index,slot in pairs(slots or {}) do
        poolSlots[index]={id=slot.id,stamp=slot.stamp,
            watch=watch and tools.watchHistory,history=history and tools.dropHistory};
    end
end

local function observePoolSlot(slot,item,name)
    -- Drop times can be shared across slots or arrive after the item ID.
    local stamp=item.DropTime or 0;
    local prior=poolSlots[slot];
    local fresh=not prior or prior.id~=item.ItemId
        or (stamp~=0 and prior.stamp~=0 and stamp~=prior.stamp);
    if fresh then
        prior={id=item.ItemId,stamp=stamp};
        poolSlots[slot]=prior;
        if tools.checkFarm(name) then
            tools.farmAlert=true;
            tools.playSound('farm');
        end
    elseif stamp~=0 then
        prior.stamp=stamp;
    end
    -- The Session watch list and Pool History have independent reset dates.
    if prior.watch~=tools.watchHistory then
        prior.watch=tools.watchHistory;
        tools.watchHistory[name]=(tools.watchHistory[name] or 0)+1;
        if tools.activity then tools.activity(); end
    end
    if prior.history==tools.dropHistory then return; end
    prior.history=tools.dropHistory;
    if not tools.dropHistory[name] then table.insert(tools.dropList,name); end
    tools.dropHistory[name]=(tools.dropHistory[name] or 0)+1;
    if tools.activity then tools.activity(true); end
end

tools.getTreasurePool = function()
	local pool = {};
	local resources = AshitaCore:GetResourceManager();
	local inventory = AshitaCore:GetMemoryManager():GetInventory()
	local player = AshitaCore:GetMemoryManager():GetParty():GetMemberName(0)
	for i = 0, 9 do
		local titem = inventory:GetTreasurePoolItem(i);
		if not titem or not titem.ItemId or titem.ItemId==0 then
			poolSlots[i]=nil;
		else
			local rItem = resources:GetItemById(titem.ItemId)
			if (rItem ~= nil) then
				table.insert(pool, {
					Name = rItem.Name[1],
					item = titem,
					slot = i,
					current = {
						name = player,
						lot = string.format('%4i', titem.Lot),
						hasRolled = titem.Lot > 0 and titem.Lot < 1000,
						hasPassed = titem.Lot > 1000,
					}
				})
				observePoolSlot(i,titem,rItem.Name[1]);
			end
			
			
		end
	end
	table.sort(pool, tools.compare)
	return pool
end


tools.GetMenuName = function()
    local subPointer = ashita.memory.read_uint32(pGameMenu);
    local subValue = ashita.memory.read_uint32(subPointer);
    if (subValue == 0) then
        return '';
    end
    local menuHeader = ashita.memory.read_uint32(subValue + 4);
    local menuName = ashita.memory.read_string(menuHeader + 0x46, 16);
    return string.gsub(menuName, '\x00', '');
end

function tools.previewAlert(sound)
    local volume = global.session[sound..'Volume'] or 100;
    if volume <= 0 then return; end
    local path = addon.path:append('sounds\\'..sound..'.wav');
    if volume < 100 then
        path = require('utils/alertvolume')(path, sound, volume);
        if not path then
            print('[Lootz] Could not prepare the '..sound..' alert at the selected volume.');
            return;
        end
    end
    ashita.misc.play_sound(path);
end

function tools.playSound(trigger)
    local sound = trigger == 'farm' and 'pool' or trigger;
    local flag = trigger..'Alert';
    if tools[flag] and global.session[sound..'Alert'] then
        tools[flag] = false;
        tools.previewAlert(sound);
    end
end

tools.getTempItems = function()
	tempItems = {sortedList = {}};
	if inv ~= nil and res ~= nil then
		for i = 1, 80 do
			local item = inv:GetContainerItem(3, i);
			
			if item ~= nil and item.Id ~= 0 then

					local itemResource = res:GetItemById(item.Id);
					local itemName = "Unknown Item";
					
					if itemResource ~= nil then
						-- Probes 1-indexed first, then 0-indexed, then combat log descriptors
						if itemResource.Name and itemResource.Name[1] then
							itemName = itemResource.Name[1];
						elseif itemResource.Name and itemResource.Name[0] then
							itemName = itemResource.Name[0];
						elseif itemResource.LogNameSingular and itemResource.LogNameSingular[1] then
							itemName = itemResource.LogNameSingular[1];
						elseif itemResource.LogNameSingular and itemResource.LogNameSingular[0] then
							itemName = itemResource.LogNameSingular[0];
						end
					end
					tempItems[itemName] = item.Count;
					table.insert(tempItems.sortedList,itemName);
			end
		end
		return tempItems;
	else
		print("Error: Core managers could not be accessed.");
	end
end;
tools.getContItemCount = function(cont,itm)
	local itmCount = 0;
	
	local itemList = tools.getContainerItems(cont);	
	for i = 1, #itemList do
	--print(tostring(i) .. ' ' .. itemList[i].name);
		if itemList[i].name == itm then
			itmCount = itmCount + itemList[i].count;
		end;
	end;
	return itmCount;
end;
tools.getContainerItems = function(cont)
	local contItems = {};
	local inv = AshitaCore:GetMemoryManager():GetInventory();
	if inv ~= nil and res ~= nil then
		local bagCount = 1;
		for i = 1, 80 do
			local item = inv:GetContainerItem(cont, i);
			local itemName = "Unknown Item";
			local itemCount = 0;
			
			if item ~= nil and item.Id ~= 0 then

					local itemResource = res:GetItemById(item.Id);
					
					
					if itemResource ~= nil then
						-- Probes 1-indexed first, then 0-indexed, then combat log descriptors
						if itemResource.Name and itemResource.Name[1] then
							itemName = itemResource.Name[1];
						elseif itemResource.Name and itemResource.Name[0] then
							itemName = itemResource.Name[0];
						elseif itemResource.LogNameSingular and itemResource.LogNameSingular[1] then
							itemName = itemResource.LogNameSingular[1];
						elseif itemResource.LogNameSingular and itemResource.LogNameSingular[0] then
							itemName = itemResource.LogNameSingular[0];
						end
					else	
						itemName = 'nil'
					end
					contItems[bagCount]= {name = itemName, count = item.Count};
					bagCount = bagCount +1;
					--table.insert(contItems.sortedList,itemName);
			end
		end
		--table.sort(contItems.sortedList, caseInsComapre); 
		return contItems;
	else
		print("Error: Core managers could not be accessed.");
	end
end;
tools.jpMidnight = function()
    -- Shift current UTC timestamp forward by 9 hours for JST and get the date table
    local jst = os.date("!*t", os.time() + (9 * 3600))
    
    -- Total seconds passed so far today in Japan
    local seconds_passed = (jst.hour * 3600) + (jst.min * 60) + jst.sec
    
    -- Total seconds remaining until 24:00:00 (00:00:00 next day)
    local total_seconds_left = 86400 - seconds_passed
    
    -- Break down into whole hours and remaining seconds
    local hours = math.floor(total_seconds_left / 3600)
	local minutes = math.floor((total_seconds_left % 3600) / 60)
	local seconds = total_seconds_left % 60
    
    return string.format("%02d:%02d:%02d", hours, minutes, seconds)
end
tools.longestString = function(a,b)
	if string.len(a) > string.len(b) then
		return a
	else
		return b
	end;
end
function tools.GetTimestamp()
    local pVanaTime = ashita.memory.find('FFXiMain.dll', 0, 'B0015EC390518B4C24088D4424005068', 0, 0);
    local pointer = ashita.memory.read_uint32(pVanaTime + 0x34);
    local rawTime = ashita.memory.read_uint32(pointer + 0x0C) + 92514960;
    local timestamp = {};
    timestamp.day = math.floor(rawTime / 3456);
    timestamp.hour = math.floor(rawTime / 144) % 24;
    timestamp.minute = math.floor((rawTime % 144) / 2.4);
    return timestamp;
end

function tools.GetWeather()
    local pWeather = ashita.memory.find('FFXiMain.dll', 0, '66A1????????663D????72', 0, 0);
    local pointer = ashita.memory.read_uint32(pWeather + 0x02);
    return const.weather[ashita.memory.read_uint8(pointer + 0)];
end

function tools.GetMoon()
    local timestamp = tools.GetTimestamp();
    local moon_index = ((timestamp.day + 26) % 84) + 1;
    local moon_table = {};
    moon_table.moonPhase = const.moonPhase[moon_index];
    moon_table.moonPhasePercent = const.moon[moon_index].percent;
    return moon_table;
end


return tools;

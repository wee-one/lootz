local sessionPackets = require('utils/sessionpackets');
local chestTimer = require('utils/chest');
local stealSeconds, mugSeconds = 0, 0;
local ignoreSteal,ignoreMug;
local stealUntil,mugUntil=0,0;
local STEAL_RECAST, MUG_RECAST = 60, 65;
local colors, imgui = const.colors, const.imgui;
local session = {gilArrow=colors.white, itemArrow=colors.white, stealArrow=colors.white};
session.mugCount, session.stealCount = 0, 0;
local collapsed = {};
local results = require('utils/results');
local itemIcon = require('utils/itemicons');
local GIL_ID = 65535;

function session.reset(characterChanged)
    tools.resetSession(characterChanged);
    session.mugCount, session.stealCount = 0, 0;
    session.gilArrow, session.itemArrow, session.stealArrow = colors.white, colors.white, colors.white;
    stealSeconds, mugSeconds, collapsed = 0, 0, {};
    chestTimer.reset();
    -- A reset must not immediately re-import an already-running cooldown.
    ignoreSteal,ignoreMug=true,true;
    stealUntil,mugUntil=0,0;
    if characterChanged then sessionPackets.reset(); end
end

local function addItem(rows,id,entry,count)
    results.add(rows,id,entry.name,count);
    rows[#rows].color=tools.getColor(entry.name);
end

local function countdown(seconds)
    return ('%d:%02d'):format(math.floor(seconds / 60), seconds % 60);
end

local function section(label)
    imgui.Separator();
    local prefix = collapsed[label] and '+ ' or '- ';
    if imgui.SmallButton(prefix .. label .. '###session_' .. label) then
        collapsed[label] = not collapsed[label];
    end
    return not collapsed[label];
end

local function sessionRows(c)
    local watched, obtained, total = {}, {quantityOnly=true}, 0;
    if c.showFarmList then
        for _, term in ipairs(c.farmTerms) do
            if term.enabled then
                watched[#watched+1] = {name=term.name, count=0};
            end
        end
    end
    if c.showObtained or #watched > 0 then
        for key, entry in pairs(tools.obtainHistory) do
            local count = tools.sessionCount(entry);
            if count > 0 then
                for _, watch in ipairs(watched) do
                    if tools.matchesFarm(entry.name, watch.name) then
                        watch.count = watch.count + count;
                    end
                end
                if c.showObtained then
                    addItem(obtained,key,entry,count);
                    local row=obtained[#obtained];
                    row.batch,row.recent=tools.sessionLatest(entry);
                    obtained.latestBatch=math.max(obtained.latestBatch or 0,row.batch or 0);
                    total = total + count;
                end
            end
        end
    end
    for _,watch in ipairs(watched) do
        local pooled = 0;
        for name,count in pairs(tools.watchHistory) do
            if tools.matchesFarm(name, watch.name) then pooled = pooled + count; end
        end
        watch.count = pooled .. '/' .. watch.count;
    end
    local stolen = {quantityOnly=true,latest=tools.lastStolen};
    if c.showStolen then
        for _,id in ipairs(tools.stolenList) do
            local entry=tools.stolenHistory[id];
            if id==0 then stolen.failed='x'..entry.count;
            else addItem(stolen,id,entry,entry.count); end
        end
    end
    return watched, obtained, total, stolen;
end

local function drawItems(label,rows,size)
    if #rows==0 then return; end
    local pending='scroll'..label;
    local limit=require('utils/windowstyle').itemLimit(global.session);
    if #rows>limit and global.session.autoScroll~=false then rows.scrollTo=tools[pending]; end
    tools[pending]=nil;
    imgui.PushID(label);
    results.draw(rows,'session'..label,size,colors.ember,rows.latest,'##session_items',limit);
    imgui.PopID();
end

function session.saveRecasts(saved)
    saved.stealUntil,saved.mugUntil=stealUntil,mugUntil;
end

function session.loadRecasts(saved)
    stealUntil,mugUntil=saved.stealUntil or 0,saved.mugUntil or 0;
    local now=os.time();
    stealSeconds,mugSeconds=math.max(0,stealUntil-now),math.max(0,mugUntil-now);
    ignoreSteal,ignoreMug=false,false;
end

function session.updateRecasts()
    local memory = AshitaCore:GetMemoryManager();
    local recast = memory and memory.GetRecast and memory:GetRecast();
    if not recast then
        local now=os.time();
        stealSeconds,mugSeconds=math.max(0,stealUntil-now),math.max(0,mugUntil-now);
        return;
    end
    local steal, mug = 0, 0;
    -- Ability timers occupy dynamic slots and report ticks at 60 Hz.
    for slot=1,31 do
        local id = recast:GetAbilityTimerId(slot);
        if id==STEAL_RECAST then steal=math.ceil(recast:GetAbilityTimer(slot)/60);
        elseif id==MUG_RECAST then mug=math.ceil(recast:GetAbilityTimer(slot)/60); end
    end
    if steal==0 or session.stealCount>0 then ignoreSteal=false; end
    if mug==0 or session.mugCount>0 then ignoreMug=false; end
    if ignoreSteal then steal=0; end
    if ignoreMug then mug=0; end
    local now=os.time();
    if tools.activity and ((steal>0 and stealSeconds==0 and stealUntil<=now)
        or (mug>0 and mugSeconds==0 and mugUntil<=now)) then
        tools.activity();
    end
    stealUntil,mugUntil=steal>0 and now+steal or 0,mug>0 and now+mug or 0;
    if steal>0 then
        tools.stealAlert=true;
    elseif stealSeconds>0 and tools.stealAlert then
        tools.playSound('steal');
        tools.stealAlert = false;
        session.stealArrow = colors.dim;
    end
    stealSeconds,mugSeconds=steal,mug;
end

function session.window()
    session.updateRecasts();
    local c,remaining=global.session,stealSeconds;
    if not c.showDrops then return; end
    local steal = c.showStealTimer and (remaining > 0 or session.stealCount > 0);
    local mug = c.showMugTimer and (mugSeconds>0 or session.mugCount>0);
    local chestSeconds = math.ceil((chestTimer.deadline - ashita.time.clock().ms) / 1000);
    local chest = c.showChestTimer and chestSeconds > 0;
    local gil = c.showGil and tools.gil > 0;
    local watched, obtained, total, stolen = sessionRows(c);
    if not (steal or mug or chest or gil or stolen.failed or #stolen > 0 or #watched > 0 or total > 0) then return; end

    local style = require('utils/windowstyle');
    local scale=c.sessionScale or c.scale;
    style.pushFont(imgui.GetFont(),(global.baseFontSize or imgui.GetFontSize())*scale);
    local layout,size=imgui.GetStyle(),imgui.GetFontSize();
    local contentWidth=9*size;
    local countLabel='Count   '..total;
    local gilGain;
    if gil or total>0 then
        local buttonWidth=imgui.CalcTextSize('+ Obtained')+2*layout.FramePadding.x;
        contentWidth=math.max(contentWidth,buttonWidth+layout.ItemSpacing.x+imgui.CalcTextSize(countLabel)+layout.FramePadding.x);
        local latest=math.max(obtained.latestBatch or 0,gil and tools.gilBatch or 0);
        if gil and tools.gilBatch==latest then gilGain='+'..tools.lastGil; end
        for _,row in ipairs(obtained) do
            if row.batch==latest then row.gain='+'..row.recent; end
        end
    end
    for _,rows in ipairs({obtained,stolen}) do
        rows.showIcons=c.showSessionIcons;
        if #rows>0 then
            rows.opacity=1-(c.sessionTransparency or c.transparency)/100;
            local scrollbar=#rows>style.itemLimit(c) and layout.ScrollbarSize or 0;
            contentWidth=math.max(contentWidth,results.measure(rows,size)+scrollbar);
        end
    end
    local function measureLine(label,value,gain,itemId)
        local width=imgui.CalcTextSize(label)+layout.ItemSpacing.x+results.quantityWidth(tostring(value),gain);
        if itemId then width=width+size+layout.ItemSpacing.x; end
        contentWidth=math.max(contentWidth,width+2*layout.FramePadding.x);
    end
    local stealText=remaining>0 and countdown(remaining) or 'Ready';
    local mugText=mugSeconds>0 and countdown(mugSeconds) or 'Ready';
    local stealLabel=session.stealCount>0 and ('Steal ('..session.stealCount..')') or 'Steal';
    local mugLabel=session.mugCount>0 and ('Mug ('..session.mugCount..')') or 'Mug';
    local chestText=chest and countdown(chestSeconds);
    local gilIcon=c.showSessionIcons~=false and GIL_ID;
    if gil then measureLine('Gil',tools.gil,gilGain,gilIcon); end
    if stolen.failed then measureLine('Nothing',stolen.failed); end
    if steal then measureLine(stealLabel,stealText); end
    if mug then measureLine(mugLabel,mugText); end
    if chest then measureLine('Next chest',chestText); end
    for _,row in ipairs(watched) do measureLine(row.name,row.count); end
    imgui.SetNextWindowBgAlpha(1 - (c.sessionTransparency or c.transparency) / 100);
    imgui.SetNextWindowSize({math.ceil(contentWidth+2*layout.WindowPadding.x+4),0}, ImGuiCond_Always);
    if imgui.Begin('obtainedWindow', true, ImGuiWindowFlags_NoDecoration) then
        style.heading(style.emberText, 'Session');
        imgui.PushStyleVar(ImGuiStyleVar_FrameBorderSize, 0);
        style.buttons(colors.ember, true);
        imgui.PushStyleColor(ImGuiCol_Text, colors.ember);
        imgui.SameLine();
        local right = imgui.GetCursorPosX() + imgui.GetContentRegionAvail();
        local closeWidth = imgui.CalcTextSize('X') + 2 * layout.FramePadding.x;
        style.pushFont(global.iconFont, imgui.GetFontSize());
        local width = closeWidth + layout.ItemSpacing.x + imgui.CalcTextSize(ICON_FA_GEAR) + 2 * layout.FramePadding.x;
        imgui.SetCursorPosX(math.max(imgui.GetCursorPosX(), right - width));
        local hovered = style.headerControls(width);
        if hovered and style.cog(ICON_FA_GEAR .. '##session_settings',colors.ember) then
            require('utils/controlpanel').openPage('session');
        end
        imgui.PopFont();
        if hovered then
            imgui.SameLine();
            if imgui.SmallButton('X##session_close') then
                c.showDrops = false;
                global.save();
            end
        end
        imgui.PopStyleColor(1);

        local start=imgui.GetCursorPosX();
        local available=imgui.GetContentRegionAvail();
        local edge=start+available-layout.FramePadding.x;
        local function line(name,color,value,tint,gain,itemId)
            imgui.SetCursorPosX(start+layout.FramePadding.x);
            if itemId then itemIcon(itemId,size); end
            imgui.TextColored(color,name);
            results.quantity(edge,tostring(value),tint or colors.white,gain);
        end
        if gil or total > 0 then
            local expanded=section('Obtained');
            imgui.SameLine();
            imgui.SetCursorPosX(edge-imgui.CalcTextSize(countLabel));
            imgui.TextColored(colors.gray,countLabel);
            if expanded then
                if gil then line('Gil',colors.gold,tools.gil,nil,gilGain,gilIcon); end
                drawItems('Obtained',obtained,size);
            end
        end
        if (stolen.failed or #stolen>0) and section('Stolen') then
            if stolen.failed then line('Nothing',colors.gray,stolen.failed); end
            drawItems('Stolen',stolen,size);
        end
        if (steal or mug or chest) and section('Timers') then
            if steal then
                local tint = remaining <= 0 and colors.green or remaining < 120 and colors.yellow or colors.gray;
                line(stealLabel,colors.gray,stealText,tint);
            end
            if mug then
                local tint=mugSeconds<=0 and colors.green or mugSeconds<120 and colors.yellow or colors.gray;
                line(mugLabel,colors.gray,mugText,tint);
            end
            if chest then line('Next chest',colors.gray,chestText); end
        end
        if #watched > 0 and section('Watch') then
            for _,row in ipairs(watched) do
                line(row.name,colors.orange,row.count);
            end
        end
        imgui.PopStyleColor(3);
        imgui.PopStyleVar(1);
    end
    imgui.End();
    imgui.PopFont();
end
function session.seedPool()
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    if not inv then return; end
    for slot = 0, 9 do
        local row = inv:GetTreasurePoolItem(slot);
        if row and row.ItemId and row.ItemId > 0 then sessionPackets.seedSlot(slot, row.ItemId); end
    end
end

local function itemName(id)
    if id == 0 then return 'Nothing'; end
    local resource = AshitaCore:GetResourceManager():GetItemById(id);
    local names = resource and resource.Name;
    local name = type(names) == 'string' and names or names and (names[1] or names[0]);
    if name and name ~= '' then return name; end
    return 'Item #' .. id;
end

function session.packetIn(e, changes)
    local reward=chestTimer.packetIn(e);
    if reward then tools.addGil(reward); end
    local kind, value = sessionPackets.receive(e, changes);
    if kind == 'gil' then
        tools.addGil(value);
    elseif kind == 'mug' then
        if tools.activity then tools.activity(); end
        session.mugCount=session.mugCount+1;
        if value>0 then tools.addGil(value); end
    elseif kind == 'steal' then
        session.stealCount=session.stealCount+1;
        tools.addObtainHistory(itemName(value), 'stolen', nil, value);
        session.stealArrow, session.itemArrow, session.gilArrow = colors.white, colors.dim, colors.dim;
    elseif kind == 'drop' then
        tools.addObtainHistory(itemName(value), 'drops', nil, value);
        session.itemArrow, session.stealArrow, session.gilArrow = colors.white, colors.dim, colors.dim;
    end
end

session.packetOut = chestTimer.packetOut;
session.textIn = chestTimer.textIn;

session.commands = function(args)
	if (#args == 2 and (args[2]:any('obtainAlert'))) then
       global.session.obtainAlert = not global.session.obtainAlert
		global.manageSettings.save();
		print('Obtain alert = ' .. tostring(global.session.obtainAlert));

        return;
    end;
	if (#args == 2 and (args[2]:any('stealalert'))) then
       global.session.stealAlert = not global.session.stealAlert
		global.manageSettings.save();
		print('Steal alert = ' .. tostring(global.session.stealAlert));

        return;
    end
	
	if #args == 2 and args[2]:any('drops', 'session') then
       global.session.showDrops = not global.session.showDrops
		global.manageSettings.save();
        return;
    end
end;
return session;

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
local style = require('utils/windowstyle');
local results = require('utils/results');
local itemIcon = require('utils/itemicons');
local GIL_ID = 65535;
local showHistory,historyPage,lastEvent;

function session.reset(characterChanged)
    showHistory,historyPage,lastEvent=false,nil,nil;
    tools.resetSession(characterChanged);
    session.mugCount, session.stealCount = 0, 0;
    session.gilArrow, session.itemArrow, session.stealArrow = colors.white, colors.white, colors.white;
    stealSeconds, mugSeconds, collapsed = 0, 0, {};
    chestTimer.reset();
    -- A reset must not immediately re-import an already-running cooldown.
    ignoreSteal,ignoreMug=true,true;
    stealUntil,mugUntil=0,0;
    if characterChanged then sessionPackets.reset(); else sessionPackets.clearDefeat(); end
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

local function drawItems(label,rows,size,accent)
    if #rows==0 then return; end
    local pending='scroll'..label;
    local limit=style.itemLimit(global.session);
    if #rows>limit and global.session.autoScroll~=false then rows.scrollTo=tools[pending]; end
    tools[pending]=nil;
    imgui.PushID(label);
    if #rows>limit then style.scrollbars(accent); end
    results.draw(rows,'session'..label,size,accent,rows.latest,'##session_items',limit);
    if #rows>limit then imgui.PopStyleColor(4); end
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

local sources={drops='Treasure',fishing='Fishing',crafting='Crafting',helm='HELM',digging='Digging',
    stolen='Steal',gil='Gil',mug='Mug',chest='Chest'};

local function visibleSources(c)
    return {drops=c.showObtained,stolen=c.showStolen,gil=c.showGil,
        mug=c.showGil,chest=c.showGil,fishing=c.showObtained and c.includeFishing,
        crafting=c.showObtained and c.includeCrafting,
        helm=c.showObtained and c.includeHelm,digging=c.showObtained and c.includeDigging};
end

local function historyRows(c)
    local rows,visible={},visibleSources(c);
    for _,row in ipairs(tools.sessionHistory) do
        if visible[row.source] then rows[#rows+1]=row; end
    end
    return rows;
end

local function sessionTheme(c,history)
    if not c.sessionFollowSource then return 'session'; end
    local row;
    if history then
        row=history[#history];
    else
        local visible=visibleSources(c);
        for i=#tools.sessionHistory,1,-1 do
            local entry=tools.sessionHistory[i];
            if visible[entry.source] then row=entry; break; end
        end
    end
    if not row then return 'session'; end
    local source=row.source;
    if source=='helm' then
        local key=row.activity and row.activity:lower();
        if style.activities[key] then return key; end
    elseif source=='drops' then
        return 'pool';
    elseif source=='crafting' or source=='digging' or source=='fishing' then
        return source;
    end
    return 'session';
end

local function historyCells(rows,first,last,c,size)
    local resources=AshitaCore:GetResourceManager();
    local cells={widths={0,0,0,0},gap=imgui.GetStyle().ItemSpacing.x};
    for i=last,first,-1 do
        local row=rows[i];
        local zone=row.zone and (resources:GetString('zones.names',row.zone) or 'Zone '..row.zone) or '';
        local count=row.id==0 and '' or (row.id==GIL_ID and tostring(row.count) or 'x'..row.count);
        local cell={row.name,count,row.activity or sources[row.source],zone,id=row.id};
        cells[#cells+1]=cell;
        for col=1,4 do
            local width=imgui.CalcTextSize(cell[col]);
            cells.widths[col]=math.max(cells.widths[col],width);
        end
    end
    if c.showSessionIcons~=false then cells.widths[1]=cells.widths[1]+size+cells.gap; end
    return cells;
end

local function drawHistory(style,c,rows,size,limit,follow,cells,accent)
    if #rows==0 then imgui.TextColored(colors.gray,'No session history yet'); return; end
    local page,last,first=style.historyPage(#rows,historyPage,accent);
    if page~=historyPage then
        historyPage=page;
        cells=historyCells(rows,first,last,c,size);
    end
    local scroll=#cells>limit;
    local spacing=imgui.GetStyle().ItemSpacing.y;
    if scroll then
        style.scrollbars(accent);
        imgui.PushStyleColor(ImGuiCol_ChildBg,{0,0,0,0});
        imgui.BeginChild('##session_history_'..historyPage,{0,imgui.GetTextLineHeightWithSpacing()*limit},0);
    end
    imgui.PushStyleVar(ImGuiStyleVar_CellPadding,{cells.gap/2,spacing/2});
    if imgui.BeginTable('##session_events',4,ImGuiTableFlags_NoSavedSettings) then
        for col,label in ipairs({'Item','Quantity','Source','Zone'}) do
            imgui.TableSetupColumn(label,ImGuiTableColumnFlags_WidthFixed,math.max(1,cells.widths[col]));
        end
        for i,cell in ipairs(cells) do
            imgui.TableNextRow();
            imgui.TableNextColumn();
            if c.showSessionIcons~=false then
                if cell.id==0 then imgui.Dummy({size,size}); imgui.SameLine();
                else itemIcon(cell.id or cell[1],size); end
            end
            local tint=cell.id==GIL_ID and colors.gold or cell.id==0 and colors.gray or tools.getColor(cell[1]);
            imgui.TextColored(tint,cell[1]);
            if scroll and i==1 and follow then imgui.SetScrollHereY(0); end
            imgui.TableNextColumn();
            imgui.SetCursorPosX(imgui.GetCursorPosX()+math.max(0,cells.widths[2]-imgui.CalcTextSize(cell[2])));
            imgui.TextColored(tint,cell[2]);
            imgui.TableNextColumn();
            imgui.TextColored(colors.gray,cell[3]);
            imgui.TableNextColumn();
            imgui.TextColored(colors.gray,cell[4]);
        end
        imgui.EndTable();
    end
    imgui.PopStyleVar(1);
    if scroll then imgui.EndChild(); imgui.PopStyleColor(5); end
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

    local scale=c.sessionScale or c.scale;
    style.pushFont(imgui.GetFont(),(global.baseFontSize or imgui.GetFontSize())*scale);
    local layout,size=imgui.GetStyle(),imgui.GetFontSize();
    local contentWidth=11*size;
    local history,follow,limit,cells;
    local countLabel='Count   '..total;
    local gilGain;
    local stealText=remaining>0 and countdown(remaining) or 'Ready';
    local mugText=mugSeconds>0 and countdown(mugSeconds) or 'Ready';
    local stealLabel=session.stealCount>0 and ('Steal ('..session.stealCount..')') or 'Steal';
    local mugLabel=session.mugCount>0 and ('Mug ('..session.mugCount..')') or 'Mug';
    local chestText=chest and countdown(chestSeconds);
    local gilIcon=c.showSessionIcons~=false and GIL_ID;
    if showHistory then
        history=historyRows(c);
        follow=c.autoScroll~=false and lastEvent~=history[#history];
        lastEvent=history[#history];
        if follow then historyPage=nil; end
        limit=style.itemLimit(c,true);
        local first,last=1,0;
        if #history>0 then historyPage,last,first=style.historyRange(#history,historyPage); end
        cells=historyCells(history,first,last,c,size);
        local widths=cells.widths;
        contentWidth=math.max(17*size,widths[1]+widths[2]+widths[3]+widths[4]+4*cells.gap);
        if last-first+1>limit then contentWidth=contentWidth+layout.ScrollbarSize; end
    else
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
        if gil then measureLine('Gil',tools.gil,gilGain,gilIcon); end
        if stolen.failed then measureLine('Nothing',stolen.failed); end
        if steal then measureLine(stealLabel,stealText); end
        if mug then measureLine(mugLabel,mugText); end
        if chest then measureLine('Next chest',chestText); end
        for _,row in ipairs(watched) do measureLine(row.name,row.count); end
    end
    imgui.SetNextWindowBgAlpha(1 - (c.sessionTransparency or c.transparency) / 100);
    imgui.SetNextWindowSize({math.ceil(contentWidth+2*layout.WindowPadding.x+4),0}, ImGuiCond_Always);
    if imgui.Begin('obtainedWindow', true, ImGuiWindowFlags_NoDecoration) then
        local theme=sessionTheme(c,history);
        local accent=style.accent(theme);
        style.heading(style.titleColor(theme), showHistory and 'Session History' or 'Session');
        imgui.PushStyleVar(ImGuiStyleVar_FrameBorderSize, 0);
        style.buttons(accent, true);
        imgui.PushStyleColor(ImGuiCol_Text, accent);
        imgui.SameLine();
        local right = imgui.GetCursorPosX() + imgui.GetContentRegionAvail();
        local closeWidth = imgui.CalcTextSize('X') + 2 * layout.FramePadding.x;
        style.pushFont(global.iconFont, imgui.GetFontSize());
        local width = closeWidth + layout.ItemSpacing.x + imgui.CalcTextSize(ICON_FA_GEAR) + 2 * layout.FramePadding.x;
        width=width+layout.ItemSpacing.x+imgui.CalcTextSize(ICON_FA_CLOCK_ROTATE_LEFT)+4;
        imgui.SetCursorPosX(math.max(imgui.GetCursorPosX(), right - width));
        local hovered = style.headerControls(width);
        local switch=hovered and style.historyToggle(showHistory,accent);
        if hovered then imgui.SameLine(); end
        if hovered and style.cog(ICON_FA_GEAR .. '##session_settings',accent) then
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

        if showHistory then
            imgui.Separator();
            drawHistory(style,c,history,size,limit,follow,cells,accent);
        else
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
                    drawItems('Obtained',obtained,size,accent);
                end
            end
            if (stolen.failed or #stolen>0) and section('Stolen') then
                if stolen.failed then line('Nothing',colors.gray,stolen.failed); end
                drawItems('Stolen',stolen,size,accent);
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
        end
        if switch then showHistory=not showHistory; end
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
    if reward then tools.addGil(reward,'chest'); end
    local kind, value, monster = sessionPackets.receive(e, changes);
    if kind == 'gil' then
        tools.addGil(value,'gil',monster);
    elseif kind == 'mug' then
        if tools.activity then tools.activity(); end
        session.mugCount=session.mugCount+1;
        if value>0 then tools.addGil(value,'mug'); end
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

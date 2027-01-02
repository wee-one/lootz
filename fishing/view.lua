local ui,colors = const.imgui,const.colors;
local accent;
local style = require('utils/windowstyle');
local results = require('utils/results');
local prices = require('utils/itemprices');
local inventory = require('core/inventory');
local data = require('fishing/data');
local model = require('fishing/model');
local tracker = require('fishing/tracker');
local icon = require('utils/itemicons');
local priceEditorPopup=require('utils/priceeditor');
local rateDisplay=require('utils/gph');
local luShangsRod = 17386;
local view = {};
local history,page;

function view.reset()
    history,page=false,nil;
end

local function number(n)
    local s=tostring(math.floor(n));
    return (s:reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,',''));
end

-- Keep the original window ID so the cast display retains its position.
local function castWindow()
    local accent=style.accent('cast');
    local cast = tracker.cast;
    if not global.session.pinFishing and not cast.visible then return; end
    ui.SetNextWindowBgAlpha(1-global.session.transparency/100);
    local layout=ui.GetStyle();
    local known=cast.identified;
    local hook=known or cast.onHook;
    local feeling=known or cast.feeling;
    local width=math.max(11*ui.GetFontSize(),ui.CalcTextSize('Hook:    '..hook),
        ui.CalcTextSize('Feeling: '..feeling));
    local itemKey=cast.id or cast.identified;
    local result,valueText;
    if itemKey then
        result='Identified';
        if cast.item then
            result='Caught:   '..cast.count..' '..cast.item;
            prices.refresh();
            local value=prices.get(cast.item, 'fishing');
            if value then valueText='Value:    '..value*cast.count..' gil'; end
        end
        local textWidth=math.max(ui.CalcTextSize(result),ui.CalcTextSize(valueText or ''));
        width=math.max(width,32+layout.ItemSpacing.x+textWidth);
    end
    ui.SetNextWindowSize({math.ceil(width+2*layout.WindowPadding.x+4),0},ImGuiCond_Always);
    if ui.Begin('fishingWindow',true,ImGuiWindowFlags_NoDecoration) then
        style.heading(accent,'Cast '..(cast.number or model.session.casts));
        ui.Text('Hook:    '); ui.SameLine(); ui.TextColored(known and colors.gray or cast.hookColor,hook);
        ui.Text('Feeling: '); ui.SameLine(); ui.TextColored(known and colors.green or cast.feelingColor,feeling);
        if itemKey then
            ui.BeginGroup();
            icon(itemKey,32);
            ui.BeginGroup();
            ui.Text(result);
            if valueText then ui.Text(valueText); end
            ui.EndGroup();
            priceEditorPopup.endRow(cast.item or cast.identified,cast.id);
        end
        priceEditorPopup.popup('fishing',accent);
    end
    ui.End();
end

local function historyText(row,resources)
    local zone=resources:GetString('zones.names',row.zone) or 'Zone '..row.zone;
    local label=row.name and ((row.hq and 'HQ ' or '')..row.name..' x'..row.count) or row.outcome;
    return label,zone;
end

local function historyWidth(c,s,limit,size,layout)
    if s.followHistory and c.autoScroll~=false then page=nil; end
    local _,last,first=style.historyRange(#c.history,page);
    local resources=AshitaCore:GetResourceManager();
    local gap=layout.ItemSpacing.x;
    local width=0;
    for i=last,first,-1 do
        local row=c.history[i];
        local label,zone=historyText(row,resources);
        local iconWidth=row.name and c.showIcons~=false and size+gap or 0;
        width=math.max(width,iconWidth+ui.CalcTextSize(label)+gap+ui.CalcTextSize(zone));
    end
    return width+(last-first+1>limit and layout.ScrollbarSize or 0);
end

local function drawHistory(c,s,limit)
    local list = c.history;
    if #list==0 then ui.TextColored(colors.gray,'No fishing history yet'); return; end
    if s.followHistory and c.autoScroll~=false then page=nil; end
    local first,last;
    page,last,first=style.historyPage(#list,page,accent);
    local scroll=last-first+1>limit;
    if scroll then
        style.scrollbars(accent);
        ui.BeginChild('##fish_history_'..page,{0,ui.GetTextLineHeightWithSpacing()*limit},0);
    end
    local resources=AshitaCore:GetResourceManager();
    for i=last,first,-1 do
        local row=list[i];
        local label,zone=historyText(row,resources);
        local edge=ui.GetCursorPosX()+ui.GetContentRegionAvail();
        ui.BeginGroup();
        if row.name and c.showIcons~=false then
            local entry=c.catalog[row.name:lower()];
            icon(row.id or (entry and entry.id) or row.name,ui.GetFontSize());
        end
        local zoneX=edge-ui.CalcTextSize(zone);
        local fits=ui.GetCursorPosX()+ui.CalcTextSize(label)+ui.GetStyle().ItemSpacing.x<=zoneX;
        ui.TextColored(row.name and colors.white or accent,label);
        if scroll and i==last and s.followHistory and c.autoScroll~=false then ui.SetScrollHereY(0); end
        if fits then ui.SameLine(); end
        ui.SetCursorPosX(math.max(ui.GetCursorPosX(),zoneX));
        ui.TextColored(colors.gray,zone);
        priceEditorPopup.endRow(row.name,row.id);
    end
    if scroll then ui.EndChild(); ui.PopStyleColor(4); end
    s.followHistory=false;
end

local function header(size,showIcons)
    if showIcons~=false then icon(luShangsRod,size); end
    style.heading(accent,'Fishing');
    local layout=ui.GetStyle();
    local width=size+ui.CalcTextSize('X')+4*layout.FramePadding.x+layout.ItemSpacing.x;
    ui.SameLine();
    ui.SetCursorPosX(ui.GetWindowWidth()-layout.WindowPadding.x-width);
    if style.headerControls(width) then
        style.pushFont(global.iconFont or ui.GetFont(),size);
        if style.cog(ICON_FA_GEAR..'##fishSettings',accent) then
            require('utils/controlpanel').openPage('fishing');
        end
        ui.PopFont();
        ui.SameLine();
        if ui.SmallButton('X##fish_close') then model.close(); end
    end
end

function view.draw()
    accent=style.accent('fishing');
    castWindow();
    if not model.visible then return; end
    local c,s=data.config(),model.session;
    local elapsed,gross,gph=model.stats();
    gph=rateDisplay.display(model.session,gph);
    local timer=('%d:%02d:%02d'):format(math.floor(elapsed/3600),math.floor(elapsed/60)%60,elapsed%60);
    local full=inventory.freeSlots()==0;
    local opacity=1-(c.windowTransparency or global.session.transparency)/100;
    if full then opacity=math.max(opacity,0.8); end
    local scale=c.windowScale or global.session.scale;
    style.pushFont(ui.GetFont(),(global.baseFontSize or ui.GetFontSize())*scale);
    local size,layout=ui.GetFontSize(),ui.GetStyle();
    local rows={showIcons=c.showIcons, opacity=opacity};
    local limit=style.itemLimit(c,history);
    local width=style.gatheringContentWidth();
    if c.showResults~=false and history and #c.history>0 then
        width=math.max(width,historyWidth(c,s,limit,size,layout));
    elseif c.showResults~=false and not history then
        for key,count in pairs(s.items) do
            local entry=c.catalog[key];
            results.add(rows,entry.id or key,entry.name,count,prices.get(key, 'fishing'),number);
        end
        width=math.max(width,results.measure(rows,size)+(#rows>limit and layout.ScrollbarSize or 0));
    end
    local rate=s.casts>0 and math.floor(s.landed*100/s.casts+0.5) or 0;
    local stats={
        {'Casts',number(s.casts),'Landed',number(s.landed)},
        {'Items',number(s.count),'Misses',number(s.misses)},
        {'Rate',rate..'%','Gross',number(gross)},
        {'Time',timer,'GPH',number(gph),running=model.timerRunning(),
            toggleTimer=model.toggleTimer,gilColor=results.profitColor(gph)},
    };
    local labelWidth=math.max(style.timerWidth(),ui.CalcTextSize('Landed'));
    width=math.max(width,2*(labelWidth+math.max(ui.CalcTextSize(timer),ui.CalcTextSize(number(gph)),ui.CalcTextSize(number(gross))))+8*layout.CellPadding.x);
    ui.SetNextWindowBgAlpha(opacity);
    ui.SetNextWindowPos({80+12*ui.GetFontSize(),60},ImGuiCond_FirstUseEver);
    ui.SetNextWindowSize({math.ceil(width+2*layout.WindowPadding.x+4),0},ImGuiCond_Always);
    if full then ui.PushStyleColor(ImGuiCol_WindowBg,{0.58,0.035,0.035,1}); end
    local visible=ui.Begin('Fishing###lootz_fishing',true,ImGuiWindowFlags_NoDecoration);
    if full then ui.PopStyleColor(1); end
    if visible then
        ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
        style.buttons(accent,true);
        ui.PushStyleColor(ImGuiCol_Text,accent);
        header(size,c.showIcons);
        results.summary('##fishSummary',accent,opacity,labelWidth,stats);
        ui.Separator();
        local switch,clear,toggle=style.sessionControls(history,c.showResults~=false,accent,'Fishing');
        if switch then
            history,page=not history,nil;
            limit=style.itemLimit(c,history);
            if c.showResults==false then c.showResults=true; global.save(); end
        end
        if clear then
            model.clear(tracker.cast.number and not tracker.cast.finished);
            s,rows=model.session,{};
        end
        if toggle then c.showResults=c.showResults==false; global.save(); end
        ui.PopStyleColor(4);
        ui.PopStyleVar(1);
        if c.showResults~=false then
            if history then drawHistory(c,s,limit);
            elseif #rows>0 then
                local latest=s.last and c.catalog[s.last];
                local latestId=latest and (latest.id or s.last);
                if c.autoScroll~=false and s.scrollTo then rows.scrollTo=latestId; end
                style.scrollbars(accent);
                results.draw(rows,'fishing',size,accent,latestId,'##fish_items',limit);
                ui.PopStyleColor(4);
                s.scrollTo=nil;
            else ui.TextColored(colors.gray,'No catches this session'); end
        end
        priceEditorPopup.popup('fishing',accent);
    end
    ui.End();
    ui.PopFont();
end

return view;

local colors,ui = const.colors,const.imgui;
local style = require('utils/windowstyle');
local results = require('utils/results');
local poolHistory = {};
local expanded = true;

local function toggleCommon()
    global.session.hideCommon=not global.session.hideCommon;
    global.save();
end

function poolHistory.window()
    local c=global.session;
    if not c.showSummary or #tools.dropList==0 then return; end
    local rows,hidden={quantityOnly=true,showIcons=c.showHistoryIcons},0;
    for _,name in ipairs(tools.dropList) do
        local color=tools.getColor(name);
        if c.hideCommon and table.concat(color)==table.concat(colors.gray) then
            hidden=hidden+1;
        else
            results.add(rows,name,name,tools.dropHistory[name]);
            rows[#rows].color=color;
        end
    end

    local layout,font=ui.GetStyle(),ui.GetFont();
    local size=(global.baseFontSize or ui.GetFontSize())*(c.poolScale or c.scale);
    local title='Loot Pool History';
    local footer=c.hideCommon and ('Show common (%d)'):format(hidden) or 'Hide common';
    local chevron=expanded and ICON_FA_CHEVRON_DOWN or ICON_FA_CHEVRON_RIGHT;
    style.pushFont(font,style.headingSize(size));
    local titleWidth=ui.CalcTextSize(title);
    ui.PopFont();
    style.pushFont(global.iconFont or font,size);
    local gearWidth=ui.CalcTextSize(ICON_FA_GEAR)+2*layout.FramePadding.x;
    local arrowWidth=ui.CalcTextSize(chevron)+2*layout.FramePadding.x;
    ui.PopFont();
    style.pushFont(font,size);
    local controls=arrowWidth+gearWidth+2*layout.ItemSpacing.x+ui.CalcTextSize('X')+2*layout.FramePadding.x;
    local screenLimit=math.max(1,math.floor(ui.GetMainViewport().WorkSize.y*0.7/ui.GetTextLineHeightWithSpacing()));
    local limit=math.min(screenLimit,style.itemLimit(c.poolHistoryState));
    local scrollbar=#rows>limit and layout.ScrollbarSize or 0;
    local width=math.max(titleWidth+layout.ItemSpacing.x+controls,results.measure(rows,size)+scrollbar,
        ui.CalcTextSize(footer)+2*layout.FramePadding.x);
    ui.SetNextWindowBgAlpha(1-(c.poolTransparency or c.transparency)/100);
    ui.SetNextWindowSize({math.ceil(width+2*layout.WindowPadding.x+4),0},ImGuiCond_Always);
    local visible=ui.Begin('poolHistoryWindow',true,ImGuiWindowFlags_NoDecoration);
    if ui.IsWindowAppearing() then
        local viewport=ui.GetMainViewport();
        local origin,area=viewport.WorkPos,viewport.WorkSize;
        local x,y=ui.GetWindowPos();
        local left=math.max(origin.x,math.min(x,origin.x+area.x-ui.GetWindowWidth()));
        local top=math.max(origin.y,math.min(y,origin.y+area.y-ui.GetWindowHeight()));
        if left~=x or top~=y then ui.SetWindowPos({left,top},ImGuiCond_Always); end
    end
    if visible then
        style.heading(style.titleColor('poolHistory'),title);
        ui.SameLine();
        ui.SetCursorPosX(ui.GetWindowWidth()-layout.WindowPadding.x-controls);
        if style.headerControls(controls) then
            style.pushFont(global.iconFont or font,size);
            if style.cog(chevron..'###history_expand',style.titleColor('poolHistory')) then expanded=not expanded; end
            ui.SameLine();
            if style.cog(ICON_FA_GEAR..'##history_settings',style.accent('poolHistory')) then
                require('utils/controlpanel').openPage('pool');
            end
            ui.PopFont();
            ui.SameLine();
            if style.cog('X##history_close',style.accent('poolHistory')) then
                c.showSummary=false;
                global.save();
            end
        end
        if expanded then
            ui.Separator();
            results.draw(rows,'poolHistory',size,style.accent('poolHistory'),nil,'##history_items',limit);
            ui.Separator();
            ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
            style.buttons(style.accent('poolHistory'),true);
            ui.PushStyleColor(ImGuiCol_Text,style.titleColor('poolHistory'));
            if ui.SmallButton(footer..'###history_common') then toggleCommon(); end
            ui.PopStyleColor(4);
            ui.PopStyleVar(1);
        end
    end
    ui.End();
    ui.PopFont();
end
poolHistory.commands = function(args)
    if (#args == 2 and args[2]:any('history')) then
        global.session.showSummary = not global.session.showSummary;
        global.save();
        return;
    end
    if (#args == 2 and args[2]:any('common')) then
        toggleCommon();
        print('Show Common drops = ' .. tostring(not global.session.hideCommon));
        return;
    end
end;

return poolHistory;

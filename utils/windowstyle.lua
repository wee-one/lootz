local ui = const.imgui;
local style = {};
style.activities = {
    harvesting={80/255,207/255,160/255,1},
    excavation={229/255,163/255,92/255,1},
    logging={210/255,141/255,103/255,1},
    mining={178/255,139/255,232/255,1},
};
local text = {0.92, 0.93, 0.95, 1};
local off = {0.29, 0.32, 0.37, 1};
local offHover = {0.40, 0.44, 0.49, 1};
local knob = {1, 1, 1, 1};
local emberHover = {239/255,133/255,133/255,1};
local emberPressed = {185/255,74/255,74/255,1};
local function tint(color, alpha)
    return {color[1], color[2], color[3], alpha};
end

-- A lighter coral for lettering on the dark HUD. Keep Ember for filled controls.
style.emberText = {1, 148/255, 148/255, 1};
-- Layout and GetFontSize use displayed pixels. PushFont takes an unscaled
-- size and applies both ImGui scale factors, even for nested font changes.
function style.pushFont(font, pixels)
    local layout = ui.GetStyle();
    local scale = (layout.FontScaleMain or 1) * (layout.FontScaleDpi or 1);
    ui.PushFont(font, pixels / scale);
end

function style.headingSize(size)
    return math.floor(size * 1.12 + 0.5);
end
function style.heading(color, label)
    style.pushFont(ui.GetFont(),style.headingSize(ui.GetFontSize()));
    ui.TextColored(color,label);
    ui.PopFont();
end

-- Measure both windows with the active scaled font and Digging's initial
-- two label/value pairs. Wider live data can still expand either window.
function style.gatheringContentWidth()
    local gap=2*ui.GetStyle().CellPadding.x;
    local label=math.ceil(ui.CalcTextSize('Greens'));
    local value=math.ceil(ui.CalcTextSize('0% (Est 00%)'));
    return 2*(label+value)+4*gap;
end

function style.scrollbars(accent)
    ui.PushStyleColor(ImGuiCol_ScrollbarBg, {0.08,0.09,0.12,0.65});
    ui.PushStyleColor(ImGuiCol_ScrollbarGrab, tint(accent,0.50));
    ui.PushStyleColor(ImGuiCol_ScrollbarGrabHovered, tint(accent,0.75));
    ui.PushStyleColor(ImGuiCol_ScrollbarGrabActive, accent);
end

function style.buttons(accent, flat)
    ui.PushStyleColor(ImGuiCol_Button, tint(accent,flat and 0 or 0.38));
    ui.PushStyleColor(ImGuiCol_ButtonHovered, tint(accent,flat and 0.20 or 0.56));
    ui.PushStyleColor(ImGuiCol_ButtonActive, tint(accent,flat and 0.34 or 0.74));
end

-- Reserve the header space without leaving invisible click targets.
style.pricePopupId='##lootz_item_price';
local function windowHovered()
    -- The price editor takes hover from its parent, even while editing the same row.
    return ui.IsWindowHovered(bit.bor(ImGuiHoveredFlags_AllowWhenBlockedByActiveItem, ImGuiHoveredFlags_ChildWindows))
        or ui.IsPopupOpen(style.pricePopupId,0);
end

function style.headerControls(width)
    if windowHovered() then
        return true;
    end
    ui.Dummy({width,ui.GetFontSize()});
    return false;
end

function style.cog(label,accent)
    local clear={0,0,0,0};
    ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
    ui.PushStyleColor(ImGuiCol_Button,clear);
    ui.PushStyleColor(ImGuiCol_ButtonHovered,clear);
    ui.PushStyleColor(ImGuiCol_ButtonActive,clear);
    ui.PushStyleColor(ImGuiCol_Text,accent);
    local clicked=ui.SmallButton(label);
    ui.PopStyleColor(4);
    ui.PopStyleVar(1);
    return clicked;
end

function style.selection(accent)
    ui.PushStyleColor(ImGuiCol_Header, tint(accent,0.15));
    ui.PushStyleColor(ImGuiCol_HeaderHovered, tint(accent,0.25));
    ui.PushStyleColor(ImGuiCol_HeaderActive, tint(accent,0.40));
end

-- Scrolling tables draw their own child background, even below the last row.
local priceColors=11;
function style.beginPriceTable(id,columns,height,accent)
    style.scrollbars(accent);
    style.selection(accent);
    ui.PushStyleColor(ImGuiCol_ChildBg,tint(accent,0.08));
    ui.PushStyleColor(ImGuiCol_TableHeaderBg,tint(accent,0.28));
    ui.PushStyleColor(ImGuiCol_TableRowBg,tint(accent,0.04));
    ui.PushStyleColor(ImGuiCol_TableRowBgAlt,tint(accent,0.10));
    local flags=bit.bor(ImGuiTableFlags_ScrollY,ImGuiTableFlags_RowBg,ImGuiTableFlags_NoSavedSettings);
    if ui.BeginTable(id,columns,flags,{0,height}) then return true; end
    ui.PopStyleColor(priceColors);
    return false;
end

function style.endPriceTable()
    ui.EndTable();
    ui.PopStyleColor(priceColors);
end

function style.pushTabs(accent)
    ui.PushStyleColor(ImGuiCol_Tab,tint(accent,0.16));
    ui.PushStyleColor(ImGuiCol_TabHovered,tint(accent,0.54));
    ui.PushStyleColor(ImGuiCol_TabSelected,tint(accent,0.40));
    ui.PushStyleColor(ImGuiCol_TabSelectedOverline,accent);
    ui.PushStyleColor(ImGuiCol_TabDimmed,tint(accent,0.12));
    ui.PushStyleColor(ImGuiCol_TabDimmedSelected,tint(accent,0.32));
    ui.PushStyleColor(ImGuiCol_TabDimmedSelectedOverline,accent);
end

-- Keep settings controls local to this window. Pop even when Begin returns false.
function style.push(accent)
    style.scrollbars(accent);
    ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize, 1);
    ui.PushStyleVar(ImGuiStyleVar_FrameRounding, 4);
    ui.PushStyleColor(ImGuiCol_WindowBg, {0.09,0.105,0.125,1});
    ui.PushStyleColor(ImGuiCol_Border, tint(accent,0.65));
    style.buttons(accent);
    style.selection(accent);
    ui.PushStyleColor(ImGuiCol_FrameBg, {0.18,0.20,0.24,0.90});
    ui.PushStyleColor(ImGuiCol_FrameBgHovered, tint(accent,0.24));
    ui.PushStyleColor(ImGuiCol_FrameBgActive, tint(accent,0.35));
    ui.PushStyleColor(ImGuiCol_SliderGrab, accent);
    ui.PushStyleColor(ImGuiCol_SliderGrabActive, accent == const.colors.ember and emberPressed
        or {accent[1]*0.82,accent[2]*0.77,accent[3]*0.77,1});
    ui.PushStyleColor(ImGuiCol_CheckMark, accent);
    ui.PushStyleColor(ImGuiCol_Separator, tint(accent,0.30));
end

function style.pop()
    ui.PopStyleColor(19);
    ui.PopStyleVar(2);
end

-- Same one-element boolean buffer and return value as ImGui.Checkbox.
function style.switch(label, value, accent)
    local x,y = ui.GetCursorScreenPos();
    local line = ui.GetTextLineHeight();
    local height = ui.GetFrameHeight();
    local h = math.floor(line + 0.5);
    local w = math.floor(h * 1.85);
    local gap = math.ceil(line * 0.45);
    local clicked = ui.InvisibleButton('##switch_' .. label, {w + gap + ui.CalcTextSize(label), height});
    if clicked then value[1] = not value[1]; end
    local hot = ui.IsItemHovered();
    local color = hot and offHover or off;
    if value[1] then
        color = accent;
        if hot and accent == const.colors.ember then
            color = emberHover;
        elseif hot then
            color = {accent[1]+(1-accent[1])*0.25,accent[2]+(1-accent[2])*0.25,
                accent[3]+(1-accent[3])*0.25,1};
        end
    end
    local draw = ui.GetWindowDrawList();
    local top = y + math.floor((height-h)/2);
    local pad = math.max(1,math.floor(h*0.13));
    local left = x + (value[1] and w-h or 0);
    draw:AddRectFilled({x,top},{x+w,top+h},ui.GetColorU32(color),h/2);
    draw:AddRectFilled({left+pad,top+pad},{left+h-pad,top+h-pad},ui.GetColorU32(knob),h/2);
    draw:AddText({x+w+gap,top},ui.GetColorU32(text),label);
    return clicked;
end

-- Reserve the maximum's width before drawing the bar, including inside tables.
function style.includeResults(hobby, accent, inSession)
    local key = 'include' .. (hobby == 'HELM' and 'Helm' or hobby);
    local value = {global.session[key] == true};
    local label = inSession and 'Include results from ' .. hobby or 'Include ' .. hobby .. ' results in session';
    if style.switch(label, value, accent) then
        global.session[key] = value[1];
        global.save();
    end
end

local function iconButton(icon,tip,accent,enabled,size)
    style.pushFont(global.iconFont or ui.GetFont(),size or ui.GetFontSize());
    ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
    ui.PushStyleVar(ImGuiStyleVar_FramePadding,{2,0});
    style.buttons(accent,true);
    ui.PushStyleColor(ImGuiCol_Text,enabled==false and const.colors.gray or accent);
    local clicked=ui.SmallButton(icon..'##'..tip);
    ui.PopStyleColor(4);
    ui.PopStyleVar(2);
    ui.PopFont();
    if ui.IsItemHovered() then
        ui.BeginTooltip();
        ui.TextUnformatted(tip);
        ui.EndTooltip();
    end
    return clicked and enabled~=false;
end

local function timerIconSize()
    return ui.GetFontSize()*0.72;
end

function style.timerWidth()
    return ui.CalcTextSize('Time')+timerIconSize()+8;
end

function style.timerButton(running,accent)
    local size=timerIconSize();
    ui.SetCursorPosY(ui.GetCursorPosY()+(ui.GetFontSize()-size)/2);
    return iconButton(running and ICON_FA_PAUSE or ICON_FA_PLAY,
        running and 'Pause timer' or 'Start timer',accent,true,size);
end

function style.highlightTint(accent,opacity)
    return tint(accent,0.16*(opacity or 1));
end

function style.beginActivityPopup(id,accent)
    -- Blend the row highlight over a dark base so the underlying items stay hidden.
    local shade=style.highlightTint(accent);
    local alpha=shade[4];
    local bg={0.15,0.16,0.19,1};
    for i=1,3 do bg[i]=bg[i]*(1-alpha)+shade[i]*alpha; end
    ui.PushStyleColor(ImGuiCol_PopupBg,bg);
    ui.PushStyleColor(ImGuiCol_Border,accent);
    ui.PushStyleVar(ImGuiStyleVar_PopupRounding,8);
    ui.PushStyleVar(ImGuiStyleVar_PopupBorderSize,1);
    local open=ui.BeginPopup(id);
    ui.PopStyleVar(2);
    ui.PopStyleColor(2);
    return open;
end

function style.confirmButtons(width,tip)
    local right=ui.GetCursorPosX()+width;
    style.pushFont(global.iconFont or ui.GetFont(),ui.GetFontSize());
    local checkWidth=ui.CalcTextSize(ICON_FA_CHECK)+4;
    ui.PopFont();
    if iconButton(ICON_FA_XMARK,'Cancel',const.colors.coral) then ui.CloseCurrentPopup(); end
    ui.SameLine();
    ui.SetCursorPosX(right-checkWidth);
    return iconButton(ICON_FA_CHECK,tip,const.colors.green);
end

function style.historyToggle(history,accent)
    return iconButton(history and ICON_FA_LIST_UL or ICON_FA_CLOCK_ROTATE_LEFT,
        history and 'Show results' or 'Show history',accent);
end

local function sessionButtons(history,visible,accent,popup)
    local left,width=ui.GetCursorPosX(),ui.GetContentRegionAvail();
    local switch=style.historyToggle(history,accent);
    ui.SameLine();
    local eye=visible and ICON_FA_EYE_SLASH or ICON_FA_EYE;
    local toggle=iconButton(eye,visible and 'Hide' or 'Show',accent);
    style.pushFont(global.iconFont or ui.GetFont(),ui.GetFontSize());
    local clearWidth=ui.CalcTextSize(ICON_FA_TRASH)+4;
    ui.PopFont();
    ui.SameLine();
    ui.SetCursorPosX(left+width-clearWidth);
    if iconButton(ICON_FA_TRASH,'Clear session',accent) then ui.OpenPopup(popup); end
    return switch,toggle;
end

function style.sessionControls(history,visible,accent,name,note)
    local popup='Clear '..name..' session?';
    local switch,toggle=false,false;
    if windowHovered() then switch,toggle=sessionButtons(history,visible,accent,popup); end
    -- A confirmation remains interactive when the pointer leaves the parent.
    local clear=false;
    if style.beginActivityPopup(popup,accent) then
        ui.TextUnformatted(popup);
        if note then ui.TextUnformatted(note); end
        local width=math.max(ui.CalcTextSize(popup),ui.CalcTextSize(note or ''));
        if style.confirmButtons(width,'Clear session') then
            clear=true;
            ui.CloseCurrentPopup();
        end
        ui.EndPopup();
    end
    return switch,clear,toggle;
end

function style.progress(value,maximum,accent,tint,height,format)
    format=format or tostring;
    local last=format(maximum);
    local gap=ui.GetStyle().ItemSpacing.x;
    if tint then ui.TextColored(tint,format(value)); else ui.TextUnformatted(format(value)); end
    ui.SameLine();
    local width=math.max(1,ui.GetContentRegionAvail()-gap-ui.CalcTextSize(last));
    local top=ui.GetCursorPosY();
    ui.SetCursorPosY(top+math.floor((ui.GetFontSize()-height)/2));
    ui.PushStyleColor(ImGuiCol_PlotHistogram,accent);
    ui.ProgressBar(maximum>0 and value/maximum or 0,{width,height},'');
    ui.PopStyleColor(1);
    ui.SameLine();
    ui.SetCursorPosY(top);
    ui.TextUnformatted(last);
end

-- Page numbers run from the newest entries to the oldest. Lists are stored
-- in chronological order, so callers iterate from last down to first.
local historyPageSize=50;
function style.historyRange(total,page)
    local oldest=math.ceil(total/historyPageSize);
    page=math.min(page or 1,oldest);
    local last=total-(page-1)*historyPageSize;
    return page,last,math.max(1,last-historyPageSize+1),oldest;
end

function style.historyPage(total,page,accent)
    if not windowHovered() then return style.historyRange(total,page); end
    local last,first,oldest;
    page,last,first,oldest=style.historyRange(total,page);
    local layout=ui.GetStyle();
    local gap=layout.ItemSpacing.x;
    style.pushFont(global.iconFont or ui.GetFont(),ui.GetFontSize());
    local pair=ui.CalcTextSize(ICON_FA_ANGLES_LEFT)+ui.CalcTextSize(ICON_FA_CHEVRON_LEFT)+8+gap;
    ui.PopFont();
    local middle=ui.GetCursorPosX()+ui.GetContentRegionAvail()/2;
    local half=ui.CalcTextSize('951-1000')/2+gap;
    local function arrow(icon,tip,target)
        local enabled=target>=1 and target<=oldest and target~=page;
        if iconButton(icon,tip,accent,enabled) then page=target; end
    end
    ui.SetCursorPosX(math.max(ui.GetCursorPosX(),middle-half-pair));
    arrow(ICON_FA_ANGLES_LEFT,'First page',1);
    ui.SameLine();
    arrow(ICON_FA_CHEVRON_LEFT,'Previous page',page-1);
    ui.SameLine();
    ui.SetCursorPosX(middle+half);
    arrow(ICON_FA_CHEVRON_RIGHT,'Next page',page+1);
    ui.SameLine();
    arrow(ICON_FA_ANGLES_RIGHT,'Last page',oldest);
    -- Draw the range after all four buttons so it updates on the click frame.
    page,last,first=style.historyRange(total,page);
    local range=('%d-%d'):format(total-last+1,total-first+1);
    ui.SameLine();
    ui.SetCursorPosX(middle-ui.CalcTextSize(range)/2);
    ui.TextColored(accent,range);
    return page,last,first;
end

-- Keep the drag control and direct entry on a single labelled row.
function style.scaleField(label,value,width)
    ui.TextUnformatted(label..' (%)');
    local entry=math.min(width*0.38,4*ui.GetFontSize());
    ui.SetNextItemWidth(math.max(1,width-entry-ui.GetStyle().ItemSpacing.x));
    local changed=ui.SliderInt('##'..label,value,10,200,'%d%%',ImGuiSliderFlags_AlwaysClamp);
    local done=ui.IsItemDeactivatedAfterEdit();
    ui.SameLine();
    ui.SetNextItemWidth(entry);
    if ui.InputInt('##enter_'..label,value,0,0) then changed=true; end
    if changed then value[1]=math.max(10,math.min(200,value[1])); end
    return changed,ui.IsItemDeactivatedAfterEdit() or done;
end

local function themeField(id)
    local c=global.session;
    if id=='crafting' and c.crafting then return c.crafting,'accent'; end
    return c,id..'Accent';
end

function style.accent(id)
    local config,key=themeField(id);
    if config[key] then return config[key]; end
    if id=='cast' then return style.accent('fishing'); end
    if id=='poolHistory' then return style.accent('pool'); end
    if id=='crafting' then return const.colors.amethyst; end
    if id=='digging' then return const.colors.chocobo; end
    if id=='fishing' then return const.colors.ocean; end
    if id=='dynamis' then return const.colors.white; end
    return style.activities[id] or const.colors.ember;
end

function style.titleColor(id)
    local color=style.accent(id);
    return color==const.colors.ember and style.emberText or color;
end

function style.themePicker(id,label)
    local config,key=themeField(id);
    local color=style.accent(id);
    local rgb={color[1],color[2],color[3]};
    ui.PushID(id);
    style.heading(color,label or 'Theme');
    ui.SetNextItemWidth(math.min(ui.GetContentRegionAvail(),16*ui.GetFontSize()));
    local changed=ui.ColorPicker3('##theme_inline',rgb,ImGuiColorEditFlags_NoSidePreview);
    if changed then config[key]={rgb[1],rgb[2],rgb[3],1}; end
    if ui.IsItemDeactivatedAfterEdit() or (changed and not ui.IsItemActive()) then global.save(); end
    if ui.Button('Reset to Default') then
        config[key]=nil;
        global.save();
    end
    ui.PopID();
end

function style.beginGeneral(id,accent)
    local flags=bit.bor(ImGuiTableFlags_SizingStretchSame,ImGuiTableFlags_BordersInnerV,ImGuiTableFlags_NoSavedSettings);
    if not ui.BeginTable('##'..id..'_settings_columns',2,flags) then return false; end
    ui.TableNextRow();
    ui.TableNextColumn();
    style.heading(accent,'Window');
    return true;
end

function style.appearanceFields(c,accent,save,key,size,opacity,defaultTransparency)
    ui.Separator();
    style.heading(accent,'Appearance');
    local scaleKey,alphaKey=key..'Scale',key..'Transparency';
    local scale={math.floor((size or c[scaleKey] or global.session.scale)*100+0.5)};
    local alpha={opacity or c[alphaKey] or defaultTransparency or global.session.transparency or 15};
    local width=math.min(ui.GetContentRegionAvail(),16*ui.GetFontSize());
    local changed,done=style.scaleField('Scale',scale,width);
    if changed then c[scaleKey]=scale[1]/100; end
    ui.TextUnformatted('Transparency');
    ui.SetNextItemWidth(width);
    if ui.SliderInt('##Transparency',alpha,0,100,'%d%%',ImGuiSliderFlags_AlwaysClamp) then c[alphaKey]=alpha[1]; end
    if ui.IsItemDeactivatedAfterEdit() or done then save(); end
    if ui.SmallButton(defaultTransparency and 'Reset appearance' or 'Use global appearance') then
        c[scaleKey],c[alphaKey]=nil,nil;
        if size then c.scale,c.transparency=1,15; end
        save();
    end
end

function style.generalAppearance(c,accent,save,key,size,opacity)
    style.appearanceFields(c,accent,save,key,size,opacity);
    ui.Separator();
    style.heading(accent,'Results');
end

function style.hobbyResults(c,hobby,accent,save,...)
    style.generalAppearance(c,accent,save,'window',...);
    style.includeResults(hobby,accent);
    style.itemSettings(c,accent,save);
    ui.TableNextColumn();
end

function style.itemLimit(config,history)
    if config.scrollItems then return math.max(1,config.visibleItems or 10); end
    return history and 25 or math.huge;
end

function style.autoScrollSetting(config,accent,save)
    local value={config.autoScroll~=false};
    if style.switch('Auto-scroll to latest item',value,accent) then
        config.autoScroll=value[1];
        save();
    end
end

function style.itemSettings(config,accent,save)
    local icons={config.showIcons~=false};
    if style.switch('Show item icons',icons,accent) then
        config.showIcons=icons[1];
        save();
    end
    style.scrollSettings(config,accent,save);
end

function style.scrollLimitSetting(config,accent,save)
    local enabled={config.scrollItems==true};
    if style.switch('Scroll after',enabled,accent) then
        config.scrollItems=enabled[1];
        save();
    end
    ui.SameLine();
    if enabled[1] then
        local count={style.itemLimit(config)};
        ui.SetNextItemWidth(6*ui.GetFontSize());
        if ui.InputInt('items',count,1,5) then config.visibleItems=math.max(1,count[1]); end
        if ui.IsItemDeactivatedAfterEdit() then save(); end
    else
        ui.TextUnformatted('Off (expand to fit)');
    end
end

function style.scrollSettings(config,accent,save)
    style.scrollLimitSetting(config,accent,save);
    if ui.GetContentRegionAvail()>28*ui.GetFontSize() then ui.SameLine(); end
    style.autoScrollSetting(config,accent,save);
end

return style;

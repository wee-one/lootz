local ui = const.imgui;
local style = require('utils/windowstyle');
local footer = require('utils/footer');
local ember = const.colors.ember;
local panel, open = {}, {false};
local defaultPage = {id='global', label='Global', icon=ICON_FA_SLIDERS};
local current = defaultPage;
local focusRequested = false;
local editingScale;
local faces, names = {}, {'Ashita'};
local recommended = {
    Ashita=1, ['Segoe UI']=1.20, ['Segoe UI Semibold']=1.15,
    Tahoma=1.10, Verdana=1.05, Consolas=1.10,
};
local choices = {
    {'Segoe UI', 'segoeui.ttf'}, {'Segoe UI Semibold', 'seguisb.ttf'},
    {'Tahoma', 'tahoma.ttf'}, {'Verdana', 'verdana.ttf'}, {'Consolas', 'consola.ttf'},
};

-- Ashita's font atlas can only be changed outside the render callback.
function panel.loadFonts()
    for _, entry in ipairs(choices) do
        local ok, face = pcall(ui.AddFontFromFileTTF, 'C:\\Windows\\Fonts\\' .. entry[2], 16);
        if ok and face and not faces[entry[1]] then
            faces[entry[1]] = face;
            names[#names+1] = entry[1];
        end
    end
end

function panel.beginFrame()
    local c = global.session;
    global.baseFontSize = ui.GetFontSize();
    global.iconFont = ui.GetFont();
    style.pushFont(faces[c.font] or global.iconFont, global.baseFontSize * c.scale);
    style.scrollbars(ember);
    ui.PushStyleVar(ImGuiStyleVar_WindowRounding,8);
end

function panel.endFrame()
    ui.PopStyleVar(1);
    ui.PopStyleColor(4);
    ui.PopFont();
    global.iconFont, global.baseFontSize = nil, nil;
end

function panel.toggle()
    open[1] = not open[1];
    focusRequested = false;
    current, editingScale = defaultPage, nil;
end

local function alertVolume(label, sound, width)
    local key=sound..'Volume';
    local volume={global.session[key] or 100};
    local flag=sound..'Alert';
    local enabled={global.session[flag]==true};
    if style.switch(label..' alert',enabled,ember) then
        global.session[flag]=enabled[1];
        global.save();
    end
    ui.SameLine(10*ui.GetFontSize());
    ui.SetNextItemWidth(width);
    if ui.SliderInt('##'..key,volume,0,100,'%d%%',ImGuiSliderFlags_AlwaysClamp) then
        global.session[key]=volume[1];
    end
    if ui.IsItemDeactivatedAfterEdit() then global.save(); end
    ui.SameLine();
    if ui.Button('Test##'..sound) then tools.previewAlert(sound); end
end

local function valueRanges()
    local limits,unit = global.session.valueLimits,ui.GetFontSize();
    style.heading(style.emberText,'Result colors by unit price (gil)');
    ui.TextColored(const.colors.white,'White');
    ui.SameLine(6*unit);
    ui.Text('No price');
    local low=1;
    for i,key in ipairs(global.valueColors) do
        ui.TextColored(const.colors[key],key:sub(1,1):upper()..key:sub(2));
        ui.SameLine(6*unit);
        if key=='gold' then
            ui.Text(tostring(low)..' and up');
            break;
        end
        ui.Text(tostring(low)..' to');
        ui.SameLine(15*unit);
        ui.SetNextItemWidth(8*unit);
        local input={limits[key]};
        if ui.InputInt('##value_limit_'..key,input,0,0) then
            local nextLimit=limits[global.valueColors[i+1]];
            local high=nextLimit and nextLimit-1 or 2147483647;
            limits[key]=math.max(low,math.min(high,input[1]));
        end
        if ui.IsItemDeactivatedAfterEdit() then global.save(); end
        low=limits[key]+1;
    end
    if ui.SmallButton('Reset value ranges') then
        global.session.valueLimits=global.valueLimits();
        global.save();
    end
end

local function appearance(width)
    local c = global.session;
    local selected = faces[c.font] and c.font or 'Ashita';
    ui.TextUnformatted('Font');
    ui.SetNextItemWidth(width);
    if ui.BeginCombo('##font', selected) then
        for _, name in ipairs(names) do
            if ui.Selectable(name, name == selected) and name ~= c.font then
                c.fontScales = c.fontScales or T{};
                if selected == c.font then c.fontScales[selected] = c.scale; end
                c.font = name;
                c.scale = c.fontScales[name] or recommended[name];
                editingScale = nil;
                global.save();
            end
        end
        ui.EndCombo();
    end
    -- Apply scale on release so the slider stays under the pointer during a drag.
    local scale, alpha = {editingScale or math.floor(c.scale * 100 + 0.5)}, {c.transparency};
    local changed,save=style.scaleField('Scale',scale,width);
    if changed then editingScale=scale[1]; end
    if save and editingScale then
        c.scale, editingScale = editingScale / 100, nil;
    end
    ui.TextUnformatted('Transparency');
    ui.SetNextItemWidth(width);
    if ui.SliderInt('##Transparency', alpha, 0, 95, '%d%%', ImGuiSliderFlags_AlwaysClamp) then
        c.transparency = alpha[1];
    end
    if ui.IsItemDeactivatedAfterEdit() or save then global.save(); end
    local preset = recommended[c.font] or recommended.Ashita;
    if ui.SmallButton(('Use %d%% scale'):format(math.floor(preset*100+0.5))) then
        editingScale, c.scale = nil, preset;
        global.save();
    end
    ui.SameLine();
    if ui.SmallButton('Reset appearance') then
        c.font, c.scale, c.transparency = 'Ashita', 1, 15;
        c.fontScales, editingScale = T{}, nil;
        global.save();
    end
    ui.Separator();
    style.heading(style.emberText,'Alert volume');
    alertVolume('Watch','pool',width);
    alertVolume('Obtain','obtain',width);
    alertVolume('Steal','steal',width);
    ui.TextWrapped('Watch alerts sound when a match enters the pool. Obtain alerts sound when you receive it. Steal alerts sound when ready.');
    ui.Separator();
    valueRanges();
end

local pages = {
    defaultPage,
    {id='session', label='Session', icon=ICON_FA_CLOCK},
    {id='pool', label='Treasure pool', icon=ICON_FA_GEM},
    {id='crafting', label='Crafting', icon=ICON_FA_HAMMER},
    {id='digging', label='Digging', icon=ICON_FA_FEATHER},
    {id='helm', label='HELM', icon=ICON_FA_LEAF},
    {id='fishing', label='Fishing', icon=ICON_FA_FISH},
    {id='dynamis', label='Dynamis', icon=ICON_FA_HOURGLASS},
    {id='support', label='Support', icon=ICON_FA_HEADSET},
};
local helpPage = {id='help', label='Help'};
function panel.openPage(id)
    local target = id=='help' and helpPage;
    for _,page in ipairs(pages) do
        if page.id==id then target=page; break; end
    end
    if target then
        current, editingScale = target, nil;
        open[1], focusRequested = true, true;
    end
end

local function accentFor(page, helm)
    if page.id=='helm' then return style.accent(helm.activity()); end
    if page==defaultPage or page.id=='support' or page.id=='help' then return ember; end
    return style.accent(page.id);
end

local function navigation(helm,width,height,opacity)
    local unit=ui.GetFontSize();
    local rowHeight=math.floor(unit*2.25);
    -- Both sides blend over the same window background, even at low opacity.
    ui.PushStyleColor(ImGuiCol_ChildBg,{0,0,0,0});
    ui.BeginChild('##lootz_menu',{width,height},0);
    ui.PushStyleVar(ImGuiStyleVar_ItemSpacing,{0,0});
    local draw=ui.GetWindowDrawList();
    local x,y=ui.GetCursorScreenPos();
    local hovered;
    -- Resolve the click before drawing either side of the shared edge.
    for _,page in ipairs(pages) do
        if ui.InvisibleButton('##page_'..page.id,{width,rowHeight}) then
            current,editingScale=page,nil;
        end
        if ui.IsItemHovered() then hovered=page; end
    end
    local a=accentFor(current,helm);
    local fill={0.10+a[1]*0.20,0.13+a[2]*0.20,0.17+a[3]*0.20,opacity};
    for _,page in ipairs(pages) do
        local accent=accentFor(page,helm);
        local active=current==page;
        if active or hovered==page then
            draw:AddRectFilled({x,y},{x+width,y+rowHeight},ui.GetColorU32(active and fill or {0.20,0.24,0.29,opacity}),0);
        end
        if active then draw:AddRectFilled({x,y},{x+3,y+rowHeight},ui.GetColorU32(accent),0); end
        local top=y+math.floor((rowHeight-unit)/2);
        if page.icon then
            style.pushFont(global.iconFont,unit);
            draw:AddText({x+unit*0.7,top},ui.GetColorU32(accent==ember and style.emberText or accent),page.icon);
            ui.PopFont();
        end
        draw:AddText({x+unit*2.25,top},ui.GetColorU32(active and const.colors.white or {0.80,0.84,0.88,1}),page.label);
        y=y+rowHeight;
        draw:AddLine({x,y-1},{x+width,y-1},ui.GetColorU32({0.70,0.76,0.82,0.19}),1);
    end
    ui.PopStyleVar(1);
    ui.EndChild();
    ui.PopStyleColor(1);
    return fill,a;
end

local farmInput={''};
local function farmEditor(terms,run,accent)
    style.heading(style.titleColor('session'),'Saved watch terms');
    ui.TextWrapped('Enter all or part of an item name. Resetting Session pauses saved terms.');
    ui.TextUnformatted('Item name');
    ui.SetNextItemWidth(math.max(1,ui.GetContentRegionAvail()-ui.CalcTextSize('Add')-2*ui.GetStyle().FramePadding.x-ui.GetStyle().ItemSpacing.x));
    local entered=ui.InputText('##farm_term',farmInput,96,ImGuiInputTextFlags_EnterReturnsTrue);
    ui.SameLine();
    if ui.Button('Add') or entered then
        run({'/lootz','watch','add',farmInput[1]});
        farmInput[1]='';
    end
    local removeName;
    for i,term in ipairs(terms) do
        ui.PushID('farm_'..i);
        local remove=ui.SmallButton('Remove');
        ui.SameLine();
        local toggle=style.switch(term.name,{term.enabled},accent);
        ui.PopID();
        if remove then removeName=term.name; end
        if toggle then run({'/lootz','watch','toggle',term.name}); end
    end
    if removeName then run({'/lootz','watch','remove',removeName}); end
end

local function content(page,run,helm,dynamis,accent)
    local c=global.session;
    local function toggle(label,field,key)
        if style.switch(label,{c[field]},accent) then run({'/lootz',key}); end
    end
    local function setting(label,field)
        local value={c[field]};
        if style.switch(label,value,accent) then
            c[field]=value[1];
            global.save();
        end
    end
    local function windowButton(activity,key,feature)
        local action=feature.visible() and 'Hide ' or 'Show ';
        if key=='digwindow' and c.digging and c.digging.neverShow then return; end
        if ui.Button(action..activity..' window') then run({'/lootz',key}); end
    end
    local title=accent==ember and style.emberText or accent;
    local function general()
        if page.id=='session' then
            if not style.beginGeneral('session',title) then return; end
            setting('Show Session','showDrops');
            style.generalAppearance(c,title,global.save,'session');
            setting('Obtained items','showObtained');
            setting('Show item icons','showSessionIcons');
            style.scrollSettings(c,accent,global.save);
            setting('Gil','showGil');
            setting('Stolen items','showStolen');
            setting('Steal timer','showStealTimer');
            setting('Mug timer and count','showMugTimer');
            setting('Chest timer','showChestTimer');
            setting('Watch list','showFarmList');
            ui.Separator();
            style.heading(title,'Activity results');
            for _,activity in ipairs({'Digging','HELM','Fishing','Crafting'}) do
                style.includeResults(activity,accent,true);
            end
            ui.TableNextColumn();
            style.heading(title,'Session retention');
            require('utils/retention').draw(c.sessionState,function() require('utils/sessionstate').update(true); end);
            ui.Separator();
            farmEditor(c.farmTerms,run,accent);
            ui.EndTable();
        elseif page.id=='pool' then
            if not style.beginGeneral('pool',title) then return; end
            toggle('Show pool when populated','showPool','pool');
            toggle('Show pool history','showSummary','history');
            style.generalAppearance(c,title,global.save,'pool');
            setting('Show item icons in pool','showPoolIcons');
            setting('Show item icons in history','showHistoryIcons');
            toggle('Hide common items in history','hideCommon','common');
            toggle('Show priority column','showPri','pri');
            ui.Separator();
            style.heading(title,'Pool History');
            style.scrollLimitSetting(c.poolHistoryState,accent,global.save);
            ui.TableNextColumn();
            style.heading(title,'Pool History retention');
            require('utils/retention').draw(c.poolHistoryState,function() require('utils/sessionstate').update(true); end);
            ui.Separator();
            style.heading(title,'Priority labels');
            for i=1,5 do
                ui.TextUnformatted('PRI '..i);
                local label={c.priLabel[i]};
                ui.SetNextItemWidth(ui.GetContentRegionAvail()*0.68);
                if ui.InputText('##PRI '..i,label,64) then c.priLabel[i]=label[1]; end
                if ui.IsItemDeactivatedAfterEdit() then global.save(); end
            end
            ui.Separator();
            ui.TextUnformatted('Inventory Count Display');
            if ui.BeginCombo('##ownership',c.ownership or 'Always') then
                for _,mode in ipairs({'Never','Always','On hover'}) do
                    if ui.Selectable(mode,c.ownership==mode) then c.ownership=mode; global.save(); end
                end
                ui.EndCombo();
            end
            toggle('Pool alert','poolAlert','poolalert');
            ui.EndTable();
        else
            local action=dynamis.visible() and 'Hide Dynamis timer' or 'Show Dynamis timer';
            if ui.Button(action) then run({'/lootz','dyna'}); end
            style.appearanceFields(c,title,global.save,'dynamis',nil,nil,100);
        end
    end
    local function theme()
        if page.id=='session' then
            setting('Follow latest log source','sessionFollowSource');
            style.themePicker('session',c.sessionFollowSource and 'Fallback color' or 'Session');
        elseif page.id=='pool' then
            style.themePicker('pool','Treasure Pool');
            ui.Separator();
            style.themePicker('poolHistory','Pool History');
        else
            style.themePicker('dynamis','Dynamis');
        end
    end
    local function tabs()
        style.pushTabs(accent);
        if ui.BeginTabBar('##'..page.id..'_settings_tabs',ImGuiTabBarFlags_DrawSelectedOverline) then
            if ui.BeginTabItem('General') then general(); ui.EndTabItem(); end
            if ui.BeginTabItem('Theme') then theme(); ui.EndTabItem(); end
            ui.EndTabBar();
        end
        ui.PopStyleColor(7);
    end
    if page~=defaultPage and page.id~='support' and page.id~='help' then
        local left=ui.GetCursorScreenPos();
        local right=left+ui.GetContentRegionAvail();
        style.heading(title,page.label);
        ui.SameLine();
        local _,top=ui.GetCursorScreenPos();
        local bottom=top+ui.GetFrameHeight();
        -- Replace the native tabs-only border with one rule across the title row.
        ui.PushStyleVar(ImGuiStyleVar_TabBarBorderSize,0);
        if page.id=='session' or page.id=='pool' or page.id=='dynamis' then
            tabs();
        else
            local feature=page.id=='helm' and helm or page.id=='fishing' and fishing or page.id=='crafting' and crafting or digging;
            local command=page.id=='helm' and 'helm' or page.id=='fishing' and 'fishwindow' or page.id=='crafting' and 'craftwindow' or 'digwindow';
            feature.drawSettings(function() windowButton(page.label,command,feature); end);
        end
        ui.PopStyleVar(1);
        ui.GetWindowDrawList():AddLine({left,bottom},{right,bottom},ui.GetColorU32(accent),1);
        return;
    end
    style.heading(title,page.label);
    ui.Separator();
    if page==defaultPage then
        appearance(14*ui.GetFontSize());
    elseif page.id=='support' then
        ui.TextWrapped('Need help with Lootz or have a suggestion? Message me on Discord.');
        ui.TextColored(style.emberText,'@wee.one');
        local _,remaining=ui.GetContentRegionAvail();
        ui.SetCursorPosY(ui.GetCursorPosY()+math.max(0,remaining-ui.GetFontSize()));
        ui.TextDisabled(addon.version);
    elseif page.id=='help' then
        require('help').draw();
    end
end

local previousUnit;
function panel.draw(run,helm,dynamis)
    if not open[1] then return; end
    local c,unit=global.session,ui.GetFontSize();
    local width=math.ceil(math.max(10*unit,ui.CalcTextSize('Treasure pool')+3*unit));
    local height=-(ui.GetFrameHeight()+ui.GetStyle().ItemSpacing.y);
    local resized=previousUnit and previousUnit~=unit;
    previousUnit=unit;
    ui.SetNextWindowSize({width+math.ceil(39*unit),math.ceil(32*unit)},resized and ImGuiCond_Always or ImGuiCond_FirstUseEver);
    local opacity=1-c.transparency/100;
    ui.SetNextWindowBgAlpha(opacity);
    if focusRequested then
        ui.SetNextWindowFocus();
        focusRequested = false;
    end
    style.push(ember);
    local visible=ui.Begin('Lootz settings###lootz_sidebar',open,ImGuiWindowFlags_NoTitleBar);
    if visible then
        style.heading(style.emberText,'Lootz settings');
        ui.PushStyleVar(ImGuiStyleVar_ChildRounding,0);
        ui.PushStyleVar(ImGuiStyleVar_ChildBorderSize,0);
        local fill,accent=navigation(helm,width,height,opacity);
        ui.SameLine(0,0);
        style.push(accent);
        ui.PushStyleColor(ImGuiCol_ChildBg,fill);
        ui.PushStyleVar(ImGuiStyleVar_WindowPadding,{unit,unit});
        ui.BeginChild('##lootz_page_'..current.id,{0,height},ImGuiChildFlags_AlwaysUseWindowPadding);
        ui.PopStyleVar(1);
        ui.PopStyleColor(1);
        content(current,run,helm,dynamis,accent);
        ui.EndChild();
        style.pop();
        ui.PopStyleVar(2);
        if footer.closeButton() then open[1]=false; end
    end
    ui.End();
    style.pop();
end

return panel;

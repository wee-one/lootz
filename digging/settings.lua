local imgui = const.imgui;
local style = require('utils/windowstyle');
local settings = {};

local function generalSettings(digging,windowButton)
    local accent=style.accent('digging');
    if not style.beginGeneral('digging',accent) then return; end
    local d=global.session.digging;
    if windowButton and not d.neverShow then windowButton(); end
    local hidden={d.neverShow==true};
    if style.switch('Never show the Digging window',hidden,accent) then
        d.neverShow=hidden[1];
        global.manageSettings.save();
    end
    style.hobbyResults(d,'Digging',accent,global.manageSettings.save);
    style.heading(accent,'Digging skill');
    imgui.SetNextItemWidth(8*imgui.GetFontSize());
    local skill = {tonumber(d.level) or 0};
    if imgui.InputFloat('##Digging skill (0-100)', skill, 0, 0, '%.1f') then
        d.level = math.floor(math.max(0, math.min(100, skill[1])) * 10 + 0.5) / 10;
        digging.setRank();
    end
    if imgui.IsItemDeactivatedAfterEdit() then global.manageSettings.save(); end
    imgui.EndTable();
end

function settings.draw(digging,windowButton)
    style.pushTabs(style.accent('digging'));
    if imgui.BeginTabBar('##dig_settings_tabs',ImGuiTabBarFlags_DrawSelectedOverline) then
        if imgui.BeginTabItem('General') then
            generalSettings(digging,windowButton);
            imgui.EndTabItem();
        end
        if imgui.BeginTabItem('Prices') then
            require('utils/priceeditor').draw(style.accent('digging'), 'digging');
            imgui.EndTabItem();
        end
        if imgui.BeginTabItem('Theme') then
            style.themePicker('digging','Digging');
            imgui.EndTabItem();
        end
        imgui.EndTabBar();
    end
    imgui.PopStyleColor(7);
end
return settings;

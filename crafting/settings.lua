local ui=const.imgui;
local accent;
local style=require('utils/windowstyle');
local model=require('crafting/model');
local tracker=require('crafting/tracker');
local settings={};

local function option(c,key,label)
    local value={c[key]~=false};
    if style.switch(label,value,accent) then
        c[key]=value[1];
        global.save();
    end
end

local function general(windowButton)
    if not style.beginGeneral('crafting',accent) then return; end
    local c=global.session.crafting;
    windowButton();
    option(c,'autoShow','Open when crafting starts');
    style.hobbyResults(c,'Crafting',accent,global.save);
    style.heading(accent,'Craft display');
    option(c,'predict','Predict outcome during animation');
    option(c,'showSkills','Show crafting skills');
    option(c,'showCosts','Show material breakdown');
    option(c,'showBar','Show animation progress');
    ui.Separator();
    style.heading(accent,'Session retention');
    require('utils/retention').draw(c,model.saveRetention);
    ui.Separator();
    style.heading(accent,'Crafting skill levels');
    if ui.BeginTable('##craft_levels',2,ImGuiTableFlags_SizingStretchSame) then
        for id=49,56 do
            ui.TableNextColumn();
            local name=tracker.names[id];
            local level={tracker.skillLevel(id) or 0};
            if level[1]>=100 then ui.TextColored(const.colors.gold,name);
            elseif level[1]>=60 then ui.TextColored(const.colors.blue,name);
            else ui.Text(name); end
            ui.SetNextItemWidth(-1);
            if ui.InputFloat('##craft_level_'..name,level,0,0,'%.1f') then
                c.levels[name]=math.floor(math.max(0,math.min(100,level[1]))*10+0.5)/10;
            end
            if ui.IsItemDeactivatedAfterEdit() then global.save(); end
        end
        ui.EndTable();
    end
    ui.EndTable();
end

function settings.draw(windowButton)
    accent=style.accent('crafting');
    style.pushTabs(accent);
    if ui.BeginTabBar('##craft_settings',ImGuiTabBarFlags_DrawSelectedOverline) then
        if ui.BeginTabItem('General') then general(windowButton); ui.EndTabItem(); end
        if ui.BeginTabItem('Prices') then
            require('utils/priceeditor').draw(accent,'crafting');
            ui.EndTabItem();
        end
        if ui.BeginTabItem('Theme') then
            style.themePicker('crafting','Crafting');
            ui.EndTabItem();
        end
        ui.EndTabBar();
    end
    ui.PopStyleColor(7);
end

return settings;

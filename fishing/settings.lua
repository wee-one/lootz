local ui = const.imgui;
local accent;
local style = require('utils/windowstyle');
local data = require('fishing/data');
local search = {''};
local settings = {};

local function general(c, windowButton)
    if not style.beginGeneral('fishing',accent) then return; end
    windowButton();
    local pin = {global.session.pinFishing};
    if style.switch('Keep cast window open',pin,accent) then
        global.session.pinFishing=pin[1];
        global.save();
    end
    style.hobbyResults(c,'Fishing',accent,global.save);
    style.heading(accent,'Session retention');
    require('utils/retention').draw(c,require('fishing/model').saveRetention);
    ui.Separator();
    style.heading(accent,'Fishing skill');
    local level={tonumber(c.level) or 0};
    ui.SetNextItemWidth(8*ui.GetFontSize());
    if ui.InputFloat('##Fishing skill',level,0,0,'%.1f') then
        c.level=math.floor(math.max(0,math.min(100,level[1]))*10+0.5)/10;
    end
    if ui.IsItemDeactivatedAfterEdit() then global.save(); end
    ui.EndTable();
end

local gearNames={};
local function gearName(resources,id)
    if not id or id==0 then return nil; end
    if not gearNames[id] then
        local item=resources:GetItemById(id);
        local names=item and item.Name;
        local name=type(names)=='string' and names or names and (names[1] or names[0]);
        if name and name~='' and name:lower()~='unknown' then gearNames[id]=name; end
    end
    return gearNames[id];
end

local function fishingLog(c)
    ui.SetNextItemWidth(180);
    ui.InputText('Search',search,96);
    local resources=AshitaCore:GetResourceManager();
    local rows,query={},search[1]:lower();
    for _,entry in pairs(c.catchLog) do
        local pole,bait=gearName(resources,entry.rodId),gearName(resources,entry.baitId);
        if pole and bait then
            local zone=entry.zone and (resources:GetString('zones.names',entry.zone) or 'Zone '..entry.zone) or 'Unknown';
            local row={zone,pole,bait,entry.name};
            row.sortKey=table.concat(row,'\n'):lower();
            if row.sortKey:find(query,1,true) then
                row[5]=tostring(entry.count);
                rows[#rows+1]=row;
            end
        end
    end
    if #rows==0 then
        ui.TextWrapped(query~='' and 'No matching catches.' or 'No catches with a known pole and bait yet.');
        return;
    end
    table.sort(rows,function(a,b) return a.sortKey<b.sortKey; end);
    if not style.beginPriceTable('##fishingLog',5,ui.GetFontSize()*12,accent) then return; end
    for _,label in ipairs({'Zone','Pole','Bait','Fish'}) do
        ui.TableSetupColumn(label,ImGuiTableColumnFlags_WidthStretch);
    end
    ui.TableSetupColumn('Count',ImGuiTableColumnFlags_WidthFixed);
    ui.TableSetupScrollFreeze(0,1);
    ui.TableHeadersRow();
    for _,row in ipairs(rows) do
        ui.TableNextRow();
        for _,value in ipairs(row) do
            ui.TableNextColumn();
            ui.PushTextWrapPos(0);
            ui.TextUnformatted(value);
            ui.PopTextWrapPos();
        end
    end
    style.endPriceTable();
end

function settings.draw(windowButton)
    local c = data.config();
    accent=style.accent('fishing');
    style.pushTabs(accent);
    if ui.BeginTabBar('##fish_settings_tabs_v2',ImGuiTabBarFlags_DrawSelectedOverline) then
        if ui.BeginTabItem('General') then general(c,windowButton); ui.EndTabItem(); end
        if ui.BeginTabItem('Prices') then require('utils/priceeditor').draw(accent,'fishing'); ui.EndTabItem(); end
        if ui.BeginTabItem('Fishing Log') then fishingLog(c); ui.EndTabItem(); end
        if ui.BeginTabItem('Theme') then
            style.themePicker('fishing','Fishing');
            ui.Separator();
            style.themePicker('cast','Cast window');
            ui.EndTabItem();
        end
        ui.EndTabBar();
    end
    ui.PopStyleColor(7);
end

return settings;

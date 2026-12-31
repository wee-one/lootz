local ui = const.imgui;
local style = require('utils/windowstyle');
local prices = require('utils/itemprices');
local icon = require('utils/itemicons');
local editor = {};
local search, current = {''}, nil;
local selected, input;

local function stackSize(name,id)
    local resources=AshitaCore and AshitaCore:GetResourceManager();
    if not resources then return; end
    local item=type(id)=='number' and resources:GetItemById(id);
    if not item and resources.GetItemByName then
        item=resources:GetItemByName(name,0) or resources:GetItemByName(name,1);
    end
    local size=item and tonumber(item.StackSize);
    if size and size>=1 then return size; end
end

local function setAmount(edit,unit,stack)
    edit.unit,edit.stack,edit.failed=unit,stack,false;
    edit.text={tostring(unit*(stack and edit.size or 1))};
end

local function newEdit(name,id,hobby)
    local edit={name=name,icon=id or name,size=stackSize(name,id)};
    setAmount(edit,prices.get(name,hobby) or 0,false);
    return edit;
end

local function amountField(edit,id,width,accent)
    local stack=edit.stack;
    ui.PushStyleColor(ImGuiCol_CheckMark,accent);
    if ui.RadioButton('Individual',not stack) then stack=false; end
    ui.SameLine();
    if edit.size and edit.size>1 then
        if ui.RadioButton('Stack ('..edit.size..')',stack) then stack=true; end
    else
        ui.TextDisabled(edit.size and 'Not stackable' or 'Stack size unavailable');
    end
    ui.PopStyleColor(1);
    if stack~=edit.stack then setAmount(edit,edit.unit or 0,stack); end
    ui.SetNextItemWidth(width);
    if ui.InputText(id,edit.text,32,ImGuiInputTextFlags_CharsDecimal) then
        local value=tonumber(edit.text[1]);
        edit.unit=value and value>=0 and value<math.huge and math.floor(value/(stack and edit.size or 1)) or nil;
        edit.failed=false;
    end
end

local function save(edit)
    if not edit.unit then return false; end
    edit.failed=not prices.save(edit.name,edit.unit);
    return not edit.failed;
end

local function showError(edit)
    if not edit.unit then ui.TextColored(const.colors.coral,'Enter zero or more gil.');
    elseif edit.failed then ui.TextColored(const.colors.coral,'Could not save the price.'); end
end

-- Capture the item in the row's child window, then open the popup in its
-- parent so scrolling, reordering or a new catch cannot change the selection.
local requested,editing;

function editor.endRow(name,itemId)
    ui.EndGroup();
    if name and not name:match('^Item #%d+$') and ui.IsItemClicked(ImGuiMouseButton_Right) then
        requested={name=name,icon=itemId or name};
    end
end

function editor.popup(hobby,accent)
    local id='##lootz_item_price';
    if requested then
        prices.refresh();
        editing=newEdit(requested.name,requested.icon,hobby);
        requested=nil;
        ui.OpenPopup(id);
    end
    if not editing or not style.beginActivityPopup(id,accent) then return; end
    local size=ui.GetFontSize();
    icon(editing.icon,size);
    ui.TextUnformatted(editing.name);
    local hint='Gil for all hobbies and characters';
    ui.TextUnformatted(hint);
    local width=math.max(size+ui.GetStyle().ItemSpacing.x+ui.CalcTextSize(editing.name),ui.CalcTextSize(hint));
    amountField(editing,'##unit_price',width,accent);
    if style.confirmButtons(width,'Save price') and save(editing) then
        if selected==editing.name:lower() then setAmount(input,editing.unit,input.stack); end
        ui.CloseCurrentPopup();
    end
    showError(editing);
    ui.EndPopup();
end

function editor.draw(accent, hobby)
    if current ~= hobby then
        current, selected, search = hobby, nil, {''};
    end
    prices.refresh();
    ui.SetNextItemWidth(160);
    if ui.InputText('Search', search, 96) then selected = nil; end
    local keys, query = {}, search[1]:lower();
    for key, item in pairs(prices.catalog) do
        if item[hobby] and key:find(query, 1, true) then
            keys[#keys+1] = key;
        end
    end
    table.sort(keys);
    local locations = hobby=='fishing' and 'Results, History, or the cast window' or 'Results or History';
    ui.TextWrapped('Right-click an item in '..locations..' to edit its price. Use the green check to save or the red X to cancel.');
    if style.beginPriceTable('##shared_prices', 2, ui.GetFontSize()*18, accent) then
        ui.TableSetupColumn('Item', ImGuiTableColumnFlags_WidthStretch);
        ui.TableSetupColumn('Gil each', ImGuiTableColumnFlags_WidthFixed);
        ui.TableSetupScrollFreeze(0, 1);
        ui.TableHeadersRow();
        for _, key in ipairs(keys) do
            local value = prices.get(key, hobby);
            ui.TableNextRow();
            ui.TableNextColumn();
            if ui.Selectable(key, selected == key, ImGuiSelectableFlags_SpanAllColumns) then
                selected,input=key,newEdit(key,nil,hobby);
            end
            ui.TableNextColumn();
            ui.TextUnformatted(value and tostring(value) or '');
        end
        style.endPriceTable();
    end
    if not selected then
        ui.TextWrapped('Select an item to edit its price for all hobbies and characters.');
        return;
    end
    ui.TextUnformatted(selected .. ' / Gil for all hobbies and characters');
    amountField(input,'##shared_gil',130,accent);
    ui.SameLine();
    if ui.Button('Save price') and save(input) then setAmount(input,input.unit,input.stack); end
    if prices.custom(selected) then
        ui.SameLine();
        if ui.Button('Use default') then
            if prices.save(selected,nil) then
                setAmount(input,prices.get(selected,hobby) or 0,input.stack);
            else
                input.failed=true;
            end
        end
    end
    showError(input);
end

return editor;

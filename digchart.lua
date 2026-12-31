local imgui = const.imgui;
local data = require('digdata');
local style = require('utils/windowstyle');
local chart = {};
local sessionOnly = false;
local allCharacters = false;
local sortBy = 'count';

local function number(n)
    local formatted = tostring(n);
    while true do
        local nextText, replacements = formatted:gsub('^(-?%d+)(%d%d%d)', '%1,%2');
        if replacements == 0 then return formatted; end
        formatted = nextText;
    end
end

local function collect(counts, priceFor, defaults)
    local rows = {};
    local total, gil, maxCount, maxGil = 0, 0, 0, 0;
    local combined = {};
    local greens, cost = 0, 0;
    local function includeGreens(d)
        local used = sessionOnly and (d.greens or 0) or d.greensAllTime;
        greens = greens + used;
        cost = cost + used * (d.greensCost or 62);
    end
    local function include(key, name, count)
        if count <= 0 then return; end
        local entry = combined[key] or {name=name, count=0};
        entry.count = entry.count + count;
        combined[key] = entry;
    end
    includeGreens(global.session.digging);
    for key, entry in pairs(global.session.digCatalog) do
        include(key, entry.name, sessionOnly and (counts[key] or 0) or entry.count);
    end
    if allCharacters then
        local today = os.date('!%Y-%m-%d', os.time() + 9 * 3600);
        for _, profile in ipairs(data.otherProfiles()) do
            if not sessionOnly or profile.date == today then
                includeGreens(profile);
                for key, count in pairs(sessionOnly and profile.items or profile.catalog) do
                    include(key, profile.names[key] or key, count);
                end
            end
        end
    end
    for key, entry in pairs(combined) do
        local count = entry.count;
        local price = priceFor(key, defaults);
        local value = count * price;
        rows[#rows + 1] = {name=entry.name, count=count, price=price, value=value};
        total, gil = total + count, gil + value;
        maxCount, maxGil = math.max(maxCount, count), math.max(maxGil, value);
    end
    table.sort(rows, function(a, b)
        if a[sortBy] == b[sortBy] then return a.name:lower() < b.name:lower(); end
        return a[sortBy] > b[sortBy];
    end);
    return rows, total, gil, maxCount, maxGil, greens, cost;
end

local function bar(value, maximum, color)
    style.progress(value,maximum,color,nil,imgui.GetFontSize(),number);
end

function chart.draw(counts, priceFor, defaults)
    if imgui.RadioButton('Current character', not allCharacters) then allCharacters = false; end
    imgui.SameLine();
    if imgui.RadioButton('All characters', allCharacters) then allCharacters = true; end
    if imgui.RadioButton('All time', not sessionOnly) then sessionOnly = false; end
    imgui.SameLine();
    if imgui.RadioButton('Session', sessionOnly) then sessionOnly = true; end
    imgui.SameLine();
    imgui.Text('   Sort by');
    imgui.SameLine();
    if imgui.RadioButton('Frequency', sortBy == 'count') then sortBy = 'count'; end
    imgui.SameLine();
    if imgui.RadioButton('Total gil', sortBy == 'value') then sortBy = 'value'; end

    local rows, total, gil, maxCount, maxGil, greens, cost = collect(counts, priceFor, defaults);
    local net = gil - cost;
    imgui.Separator();
    imgui.TextColored(const.colors.blue, number(total) .. ' items');
    imgui.SameLine();
    imgui.TextColored(const.colors.gold, 'Gross ' .. number(gil) .. ',');
    imgui.SameLine();
    imgui.TextColored(net >= 0 and const.colors.green or const.colors.coral, 'Net ' .. number(net) .. ' gil at current prices');
    imgui.TextColored(const.colors.gray, number(greens) .. ' greens used (' .. number(cost) .. ' gil)');
    if total == 0 then
        imgui.Text(sessionOnly and 'No items dug this session.' or 'No items dug yet.');
        return;
    end

    local flags = bit.bor(ImGuiTableFlags_ScrollY, ImGuiTableFlags_RowBg, ImGuiTableFlags_NoSavedSettings);
    if not imgui.BeginTable('##digBars', 4, flags) then return; end
    imgui.TableSetupColumn('Item', ImGuiTableColumnFlags_WidthStretch, 1.6);
    imgui.TableSetupColumn('Frequency', ImGuiTableColumnFlags_WidthStretch, 1);
    imgui.TableSetupColumn('Share', ImGuiTableColumnFlags_WidthFixed);
    imgui.TableSetupColumn('Gil', ImGuiTableColumnFlags_WidthStretch, 1.6);
    imgui.TableSetupScrollFreeze(0, 1);
    imgui.TableHeadersRow();
    for _, row in ipairs(rows) do
        imgui.TableNextRow();
        imgui.TableNextColumn();
        imgui.Text(row.name);
        if imgui.IsItemHovered() then imgui.SetTooltip(row.name .. ' - ' .. number(row.price) .. ' gil each'); end
        imgui.TableNextColumn();
        bar(row.count, maxCount, const.colors.blue);
        imgui.TableNextColumn();
        imgui.Text(string.format('%.1f%%', 100 * row.count / total));
        imgui.TableNextColumn();
        bar(row.value, maxGil, const.colors.gold);
    end
    imgui.EndTable();
end

return chart;

-- Shared layout for Session, Digging and HELM.
local ui = const.imgui;
local icon = require('utils/itemicons');
local style = require('utils/windowstyle');
local priceEditorPopup=require('utils/priceeditor');
local results = {};

function results.add(rows, id, name, count, price, format)
    local total = price and price * count;
    rows[#rows+1] = {
        id=id, name=name, key=name:lower(), count=count, price=price, total=total,
        quantity='x' .. count, gil=total and format(total) or '',
    };
end

function results.quantityWidth(quantity, gain)
    local width=ui.CalcTextSize(quantity);
    if gain then width=width+ui.GetStyle().ItemSpacing.x+ui.CalcTextSize(gain); end
    return width;
end

-- Measure with the same font and size used for drawing.
function results.measure(rows, size, lost)
    local noGil = lost or rows.quantityOnly;
    local layout = ui.GetStyle();
    local pad = layout.FramePadding.x;
    local gap = layout.ItemSpacing.x;
    local function headerWidth(label)
        return math.ceil(ui.CalcTextSize(label .. ' v')) + 2 * pad;
    end
    style.pushFont(ui.GetFont(),style.headingSize(size));
    local name,qty,gil = headerWidth(rows.itemLabel or 'Item'),headerWidth('Qty'),noGil and 0 or headerWidth('Gil');
    ui.PopFont();
    for _,row in ipairs(rows) do
        local iconWidth=rows.showIcons~=false and row.id and row.id~=0 and size+gap or 0;
        name = math.max(name, iconWidth + ui.CalcTextSize(row.name));
        qty = math.max(qty, results.quantityWidth(row.quantity,row.gain) + pad);
        if not noGil then gil = math.max(gil, ui.CalcTextSize(row.gil) + pad); end
    end
    rows.gilWidth = noGil and 0 or gil + gap;
    rows.width = name + gap + qty + rows.gilWidth + 2 * pad;
    return rows.width;
end

function results.sort(rows, order)
    local column = order.column or 'key';
    table.sort(rows, function(a,b)
        local x,y = a[column],b[column];
        if x ~= y then
            -- Leave unpriced items at the bottom in either direction.
            if x == nil then return false; end
            if y == nil then return true; end
            if order.desc then return x > y; end
            return x < y;
        end
        if a.key ~= b.key then return a.key < b.key; end
        if type(a.id) ~= type(b.id) then return type(a.id)=='number'; end
        return a.id < b.id;
    end);
end

local function heading(order, column, label, edge)
    local selected = (order.column or 'key') == column;
    local title = label .. (selected and (order.desc and ' v' or ' ^') or '');
    if edge then
        ui.SameLine();
        ui.SetCursorPosX(edge - ui.CalcTextSize(title) - 2 * ui.GetStyle().FramePadding.x);
    end
    if ui.SmallButton(title .. '###sort_' .. column) then
        if selected then order.desc = not order.desc; else order.desc = column ~= 'key'; end
        order.column = column;
    end
end

local function numberAt(edge, label, color)
    ui.SameLine();
    ui.SetCursorPosX(edge - ui.CalcTextSize(label));
    ui.TextColored(color, label);
end

function results.quantity(edge,quantity,color,gain)
    if gain then
        numberAt(edge-ui.CalcTextSize(quantity)-ui.GetStyle().ItemSpacing.x,gain,const.colors.green);
    end
    numberAt(edge,quantity,color);
end

results.highlightTint=style.highlightTint;

function results.outline(a,b,accent)
    ui.GetWindowDrawList():AddRect(a,b,ui.GetColorU32(accent),3,0,1);
end

function results.profitColor(amount)
    local colors=const.colors;
    if not amount or amount==0 then return colors.white; end
    return amount>0 and colors.green or colors.coral;
end

-- Use the same label width and equal value columns on both sides.
local function cellRight(value,color)
    local offset=ui.GetContentRegionAvail()-ui.CalcTextSize(value);
    ui.SetCursorPosX(ui.GetCursorPosX()+math.max(0,offset));
    ui.TextColored(color or const.colors.white,value);
end

function results.summary(id,accent,opacity,labelWidth,rows)
    local shade=results.highlightTint(accent,opacity);
    ui.PushStyleColor(ImGuiCol_TableRowBg,shade);
    ui.PushStyleColor(ImGuiCol_TableRowBgAlt,shade);
    local flags=bit.bor(ImGuiTableFlags_NoSavedSettings,ImGuiTableFlags_RowBg,ImGuiTableFlags_PadOuterX);
    if ui.BeginTable(id,4,flags) then
        ui.TableSetupColumn('Stat',ImGuiTableColumnFlags_WidthFixed,labelWidth);
        ui.TableSetupColumn('Value',ImGuiTableColumnFlags_WidthStretch,1);
        ui.TableSetupColumn('Metric',ImGuiTableColumnFlags_WidthFixed,labelWidth);
        ui.TableSetupColumn('Gil',ImGuiTableColumnFlags_WidthStretch,1);
        for _,row in ipairs(rows) do
            ui.TableNextRow();
            ui.TableNextColumn();
            ui.TextColored(const.colors.gray,row[1]);
            if row.toggleTimer then
                ui.SameLine(0,3);
                if style.timerButton(row.running,accent) then row.toggleTimer(); end
            end
            ui.TableNextColumn();
            cellRight(row[2],row.valueColor);
            ui.TableNextColumn();
            ui.TextColored(const.colors.gray,row[3]);
            ui.TableNextColumn();
            cellRight(row[4],row.gilColor);
        end
        ui.EndTable();
        local left,top=ui.GetItemRectMin();
        local right,bottom=ui.GetItemRectMax();
        local middle=math.floor((left+right)/2);
        ui.GetWindowDrawList():AddLine({middle,top},{middle,bottom},ui.GetColorU32(shade),1);
        results.outline({left,top},{right,bottom},accent);
    end
    ui.PopStyleColor(2);
end

function results.highlight(width,size,accent,opacity)
    local x,y = ui.GetCursorScreenPos();
    local draw = ui.GetWindowDrawList();
    local a,b = {x,y-1},{x+width,y+size+1};
    draw:AddRectFilled(a,b,ui.GetColorU32(results.highlightTint(accent,opacity)),3);
    results.outline(a,b,accent);
end

local function headers(rows, order, size, accent, scroll)
    if #rows>0 or rows.itemLabel then
        local edge=ui.GetCursorPosX()+ui.GetContentRegionAvail()-(scroll and ui.GetStyle().ScrollbarSize or 0);
        style.pushFont(ui.GetFont(),style.headingSize(size));
        ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
        style.buttons(accent, true);
        ui.PushStyleColor(ImGuiCol_Text, accent);
        heading(order, 'key', rows.itemLabel or 'Item');
        heading(order, 'count', 'Qty', edge - rows.gilWidth);
        if not rows.quantityOnly then heading(order, 'total', 'Gil', edge); end
        ui.PopStyleColor(4);
        ui.PopStyleVar(1);
        ui.PopFont();
    end
end

local function drawRows(rows,order,size,accent,latest,lost,editable)
    local start,width=ui.GetCursorPosX(),ui.GetContentRegionAvail();
    local edge,pad=start+width,ui.GetStyle().FramePadding.x;
    results.sort(rows, order);
    for _,row in ipairs(rows) do
        if row.id == latest or row.gain then
            results.highlight(width,size,accent,rows.opacity);
        end
        local color = row.color or (row.price and digging.valueColor(row.price)) or const.colors.white;
        if editable then ui.BeginGroup(); end
        ui.SetCursorPosX(start + pad);
        if rows.showIcons~=false and row.id and row.id~=0 then icon(row.id,size); end
        ui.TextColored(color, row.name);
        -- The owner passes a target only on the first draw after an award.
        if rows.scrollTo and row.id==rows.scrollTo and not ui.IsItemVisible() then
            ui.SetScrollHereY(0.5);
        end
        results.quantity(edge - rows.gilWidth - pad, row.quantity, color, row.gain);
        if not lost and row.gil ~= '' then numberAt(edge - pad, row.gil, color); end
        if editable then priceEditorPopup.endRow(row.id and row.name,row.id); end
    end
end

-- Sort controls belong to the parent. Reserve the same scrollbar width
-- for the header as the row child, including on its first frame.
function results.draw(rows,order,size,accent,latest,child,limit,lost,lostTitle,lostLatest)
    local scroll=child and #rows+(lost and #lost or 0)>limit;
    -- Resolve against the active character each frame, including after a settings reload.
    local key=type(order)=='string' and order;
    if key then order=(global.session.sortOrders or {})[key] or {}; end
    local column,desc=order.column,order.desc;
    headers(rows,order,size,accent,scroll);
    if key and (order.column~=column or order.desc~=desc) then
        global.session.sortOrders=global.session.sortOrders or T{};
        global.session.sortOrders[key]=T{column=order.column,desc=order.desc};
        global.save();
    end
    if scroll then
        ui.PushStyleColor(ImGuiCol_ChildBg,{0,0,0,0});
        ui.BeginChild(child,{0,ui.GetTextLineHeightWithSpacing()*limit},0,ImGuiWindowFlags_AlwaysVerticalScrollbar);
    end
    local editable=key and (key=='digging' or key=='fishing' or key=='crafting' or key:match('^helm_'));
    drawRows(rows,order,size,accent,latest,false,editable);
    if lost and #lost>0 then
        if #rows>0 then ui.Separator(); end
        ui.TextUnformatted(lostTitle);
        drawRows(lost,order,size,accent,lostLatest,true,editable);
    end
    if scroll then ui.EndChild(); ui.PopStyleColor(1); end
end

return results;

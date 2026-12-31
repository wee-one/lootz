local priceEditorPopup=require('utils/priceeditor');
local rateDisplay=require('utils/gph');
local colors = const.colors;
local imgui  = const.imgui;

local conditions = require('utils/digconditions');
local inventory = require('inventory');
local model = require('digging/model');
local data = require('digging/data');
local panel = require('utils/controlpanel');
local itemIcon = require('utils/itemicons');
local results = require('utils/results');
local windowStyle = require('utils/windowstyle');
local view = {};
local GYSAHL_GREENS = model.greensId;
local greensStackSize;
local showHistory, historyPage, followHistory;
local scrollTo;
local wasMounted = false;
local timerOverride; -- nil follows the automatic mount and supply checks.
local dismissed, windowUntil = false, 0;

function view.reset(profileChanged)
    timerOverride=nil;
    rateDisplay.reset(global.session.digging);
    scrollTo = nil;
    if profileChanged then
        showHistory, historyPage, followHistory = false, nil, false;
        dismissed, windowUntil = false, 0;
    end
end

function view.followHistory()
    historyPage, followHistory = nil, true;
end

function view.followItem(name)
    scrollTo = name;
end

function view.onPurchase(now)
    dismissed, windowUntil = false, now + 300;
end

function view.onStart()
    dismissed = false;
end

function view.onZone()
    wasMounted = false;
end

function view.toggleWindow()
    local hiding = view.visible();
    if hiding then model.pauseTimer(); end
    dismissed = hiding and wasMounted;
    windowUntil = hiding and 0 or os.clock() + 300;
end

function view.valueColor(value)
	local valColor={};
	if value < 300 then
		return const.colors.gray;
	end
	if value >= 300 and value < 2500 then
		return const.colors.green;
	end
	if value >= 2500 and value < 5000 then
		return const.colors.blue;
	end
	if value >= 5000 and value < 10000 then
		return const.colors.purple;
	end
	if value >= 10000 then
		return const.colors.gold;
	end
	return valColor;
end

local function formatNumber(n)
    local formatted = tostring(math.floor(n or 0));
    while true do
        local k;
        formatted, k = string.gsub(formatted, '^(-?%d+)(%d%d%d)', '%1,%2');
        if (k == 0) then
            break;
        end
    end
    return formatted;
end

local function drawRightAligned(text, color)
    local winWidth = imgui.GetWindowWidth();
    local padRight = imgui.GetStyle().WindowPadding.x;
    local textW    = imgui.CalcTextSize(text);
    imgui.SameLine();
    imgui.SetCursorPosX(winWidth - padRight - textW);
    if (color ~= nil) then
        imgui.TextColored(color, text);
    else
        imgui.Text(text);
    end
end

local function drawCellRight(text, color)
    local offset = imgui.GetContentRegionAvail() - imgui.CalcTextSize(text);
    imgui.SetCursorPosX(imgui.GetCursorPosX() + math.max(0, offset));
    imgui.TextColored(color, text);
end

local function formatGreens(count)
    if not greensStackSize then
        local item = AshitaCore:GetResourceManager():GetItemById(GYSAHL_GREENS);
        if not item or not item.StackSize or item.StackSize < 1 then return tostring(count); end
        greensStackSize = item.StackSize;
    end
    return string.format('%d (%d + %d)', count, math.floor(count / greensStackSize), count % greensStackSize);
end

local function borderlessButton(label)
    imgui.PushStyleVar(ImGuiStyleVar_FrameBorderSize, 0);
    windowStyle.buttons(colors.chocobo, true);
    imgui.PushStyleColor(ImGuiCol_Text, colors.chocobo);
    local clicked = imgui.SmallButton(label);
    imgui.PopStyleColor(4);
    imgui.PopStyleVar();
    return clicked;
end

local function drawIgnored()
    imgui.Separator();
    imgui.Text('Ignored items');
    for i = #model.ignoredDigs, 1, -1 do
        local group = model.ignoredDigs[i];
        local previous = group.previous;
        if previous and not global.session.digging.items[previous] then previous = nil; end
        for _, item in ipairs(group.items) do
            imgui.Text(item.name);
            imgui.SameLine();
            if borderlessButton('Record##dig_' .. group.id .. '_' .. item.id) then
                table.remove(model.ignoredDigs, i);
                model.recordDugItem(item, previous, group.previousId, group);
                return;
            end
            imgui.TextColored(colors.gray, item.reason);
        end
        if previous then imgui.TextColored(colors.orange, 'Record replaces ' .. previous); end
        if i > 1 then imgui.Separator(); end
    end
end

local function missLabel()
    return model.missCount .. (model.missCount == 1 and ' miss' or ' misses');
end

local function drawHistory(d,size,limit)
    local list=d.history or {};
    if #list==0 then
        if model.missCount>0 then imgui.TextColored(colors.chocobo,missLabel());
        else imgui.TextColored(colors.gray,'No digging history yet'); end
        return;
    end
    local last,first;
    historyPage,last,first=windowStyle.historyPage(#list,historyPage,colors.chocobo);
    local showMisses=historyPage==1 and model.missCount>0;
    local scroll=last-first+1+(showMisses and 1 or 0)>limit;
    if scroll then
        windowStyle.scrollbars(colors.chocobo);
        imgui.PushStyleColor(ImGuiCol_ChildBg,{0,0,0,0});
        imgui.BeginChild('##dig_history_'..historyPage,{0,imgui.GetTextLineHeightWithSpacing()*limit},0);
    end
    local resources=AshitaCore:GetResourceManager();
    if showMisses then
        imgui.TextColored(colors.chocobo,missLabel());
        if followHistory and scroll then imgui.SetScrollHereY(0); end
    end
    for i=last,first,-1 do
        local row=list[i];
        local name=row.level and ('Skill up to %.1f'):format(row.level) or row.name;
        local label=row.lost and (name..' (Bag full)') or name;
        local location=resources:GetString('zones.names',row.zone) or ('Zone '..row.zone);
        imgui.BeginGroup();
        if row.name and d.showIcons~=false then itemIcon(row.id or row.name,size); end
        local gap=imgui.GetStyle().ItemSpacing.x;
        local fits=imgui.CalcTextSize(label)+gap+imgui.CalcTextSize(location)<=imgui.GetContentRegionAvail();
        imgui.PushTextWrapPos(0);
        imgui.TextColored(row.lost and colors.coral or row.level and colors.green or colors.white,label);
        if followHistory and scroll and not showMisses and i==#list then imgui.SetScrollHereY(0); end
        if fits then imgui.SameLine(); drawCellRight(location,colors.gray);
        else imgui.TextColored(colors.gray,location); end
        imgui.PopTextWrapPos();
        priceEditorPopup.endRow(row.name,row.id);
    end
    followHistory=false;
    if scroll then imgui.EndChild(); imgui.PopStyleColor(5); end
end

function view.toggleResults()
    global.session.showDigResults = not global.session.showDigResults;
    global.manageSettings.save();
end

function view.visible()
    return not global.session.digging.neverShow and not dismissed and (wasMounted or os.clock() < windowUntil);
end

view.window = function()
    local mounted = false;
    local buffs = tools.getBuffs();
    if (buffs ~= nil) then
        for _, buffId in pairs(buffs) do
            if (buffId == 252) then
                mounted = true;
                break;
            end
        end
    end

    local now = os.clock();
    if wasMounted and not mounted then
        if timerOverride then timerOverride=nil; end
        if not dismissed then windowUntil = math.max(windowUntil, now + 60); end
    end
    if not mounted then dismissed = false; end
    wasMounted = mounted;

    if mounted or now < windowUntil then
        model.checkDailyReset();
        data.refreshPrices();
        if model.lastItem ~= '' and not model.lastDiscarded then model.lastItemVal = model.getItemValue(model.lastItem); end
    end
    if view.visible() then
        local d = global.session.digging;
        local ore = conditions.read(d.level);
        local totalDug   = d.success or 0;
        local totalFails = d.fail or 0;
        local totalDigs  = totalDug + totalFails;
        local actAcc     = (totalDigs > 0) and ((totalDug / totalDigs) * 100) or 0;
        local itemLimit  = model.rank.itemLimit or 100;
        local remaining  = math.max(0, itemLimit - totalDug);

        local grossGil, rows = 0, {showIcons=d.showIcons};
        local showResults = global.session.showDigResults and not showHistory;
        if showResults and model.missCount > 0 then
            rows.itemLabel = 'Item (' .. missLabel() .. ')';
        end
        for name,count in pairs(d.items) do
            if count > 0 then
                local price = model.getItemValue(name);
                grossGil = grossGil + price * count;
                if showResults then results.add(rows,name,name,count,price,formatNumber); end
            end
        end

        local greensUsed = d.greens or 0;
        local greensCost = greensUsed * d.greensCost;
        local netProfit  = grossGil - greensCost;
        local greensLeft = inventory.totals[GYSAHL_GREENS] or 0;
        local automatic = mounted and greensLeft > 0 and remaining > 0 and not model.maxedToday();
        if automatic and timerOverride then timerOverride=nil; end
        local timing = timerOverride==true or (timerOverride==nil and automatic);
        local elapsed,avg,hourly=model.stats(d,now,timing,netProfit,totalDigs);
        hourly=rateDisplay.display(d,hourly);
        local average=formatNumber(avg);
        local timer=('%d:%02d:%02d'):format(math.floor(elapsed/3600),math.floor(elapsed/60)%60,math.floor(elapsed)%60);
        local estimated = ore.calculated;
        local accuracy = string.format('%.0f%% (Est %s)', actAcc, estimated and estimated .. '%' or '--');
        local items = string.format('%d (Est %s)', math.floor(greensLeft * actAcc / 100),
            estimated and tostring(math.floor(greensLeft * estimated / 100)) or '--');

        local zoneMsg = (model.zoneTime - now > 1) and tostring(math.floor(model.zoneTime - now)) or 'Dig';
        local secondsLeft = math.ceil(model.digTime - now);
        local digMsg = secondsLeft > 0 and ('Wait ' .. tostring(secondsLeft)) or 'Dig';
        local digStatus = (zoneMsg ~= 'Dig') and ('[Zone ' .. zoneMsg .. ']') or ('[' .. digMsg .. ']');
        local bagFull = inventory.freeSlots() == 0;
        local warning=bagFull and '[Bag full]' or '';
        local title = 'Digging (' .. model.rank.title .. ')';
        local reset = tools.jpMidnight();
        local oreTitle = ore.day and ore.day .. '  >  ' .. ore.ore or 'Elemental ore';
        local known = ore.day and ore.weather ~= 'Unknown';
        local availability = not known and 'Unknown' or ore.eligible and 'Available' or 'Unavailable';
        local skillText = string.format('Skill %.1f', d.level);
        local moonText = ore.moon or '--';
        local greensText = formatGreens(greensLeft);

        -- Measure and draw with the same font. Glyph widths can round differently
        -- at each size, so scaling the default font's measurements can clip text.
        local style = imgui.GetStyle();
        local scale = d.windowScale or global.session.scale;
        windowStyle.pushFont(imgui.GetFont(), (global.baseFontSize or imgui.GetFontSize()) * scale);
        local function width(text)
            local w = imgui.CalcTextSize(text);
            return math.ceil(w);
        end
        local gap = 2 * style.CellPadding.x;
        local labelWidth = math.max(width('Greens'), width('Gross'), width('Reset'), width('Items'),
            width('Acc'), width('Cost'), width('Net'), width('Avg'), windowStyle.timerWidth(), width('GPH'));
        local valueWidth = math.max(width(accuracy), width(items), width(greensText), width(reset),width(timer));
        local gph=formatNumber(hourly or 0);
        local gilWidth = math.max(width(formatNumber(grossGil)), width(formatNumber(greensCost)),
            width(formatNumber(netProfit)), width(average),width(gph));
        local iconSize = imgui.GetFontSize();
        local iconWidth = d.showIcons~=false and iconSize+style.ItemSpacing.x or 0;
        windowStyle.pushFont(imgui.GetFont(), windowStyle.headingSize(iconSize));
        local titleWidth = width(title);
        imgui.PopFont();
        local closeWidth = width('X') + 2 * style.FramePadding.x;
        windowStyle.pushFont(global.iconFont or imgui.GetFont(), iconSize);
        local cogWidth = width(ICON_FA_GEAR) + 2 * style.FramePadding.x;
        imgui.PopFont();
        local conditionWidth = math.max(width(skillText), width(ore.weather), width(moonText));
        local contentWidth = math.max(
            windowStyle.gatheringContentWidth(),
            iconWidth + titleWidth + width(warning) + 3 * style.ItemSpacing.x + cogWidth + closeWidth,
            width('Cooldown')+width(digStatus)+style.ItemSpacing.x,
            iconWidth + width(oreTitle) + width(availability) + style.ItemSpacing.x,
            3 * (conditionWidth + gap),
            2 * (labelWidth + math.max(valueWidth,gilWidth)) + 4 * gap
        );
        local limit=windowStyle.itemLimit(d);
        if #rows > 0 or rows.itemLabel then
            contentWidth = math.max(contentWidth,results.measure(rows,iconSize));
        end
        local lostRows, unidentified = {showIcons=d.showIcons}, d.discarded or 0;
        local lostTitle = 'Lost to full inventory';
        if showResults and unidentified > 0 then
            for name,count in pairs(d.discardedItems or {}) do
                if count > 0 then
                    unidentified = unidentified - count;
                    results.add(lostRows,name,name,count,model.getItemValue(name),formatNumber);
                end
            end
            if unidentified > 0 then
                results.add(lostRows,false,'Unidentified',unidentified,nil,formatNumber);
            end
            contentWidth = math.max(contentWidth,width(lostTitle),results.measure(lostRows,iconSize,true));
        end

        local scroll=#rows+#lostRows>limit;
        if scroll then contentWidth=contentWidth+style.ScrollbarSize; end
        if showResults then
            local recordWidth = width('Record') + 2 * style.FramePadding.x + style.ItemSpacing.x;
            for _, group in ipairs(model.ignoredDigs) do
                if group.previous then contentWidth = math.max(contentWidth, width('Record replaces ' .. group.previous)); end
                for _, item in ipairs(group.items) do
                    contentWidth = math.max(contentWidth, width(item.name) + recordWidth, width(item.reason));
                end
            end
        end

        local windowAlpha = 1 - (d.windowTransparency or global.session.transparency or 15) / 100;
        if bagFull then
            -- Keep the stop warning visible even with a transparent background.
            windowAlpha = math.max(windowAlpha, 0.8);
            imgui.PushStyleColor(ImGuiCol_WindowBg, {0.58, 0.035, 0.035, 1});
        end
        imgui.SetNextWindowBgAlpha(windowAlpha);
        imgui.SetNextWindowSize({math.ceil(contentWidth + 2 * style.WindowPadding.x + 4), 0}, ImGuiCond_Always);
        local visible = imgui.Begin('diggingWindow', true, ImGuiWindowFlags_NoDecoration);
        if bagFull then imgui.PopStyleColor(1); end
        if visible then
            if timing then model.resumeTimer(elapsed,now); end
            if d.showIcons~=false then itemIcon('Chocobo Fthr.', iconSize); end
            windowStyle.heading(colors.chocobo, title);
            local closeX = imgui.GetWindowWidth() - style.WindowPadding.x - closeWidth;
            local cogX = closeX - style.ItemSpacing.x - cogWidth;
            if bagFull then
                imgui.SameLine();
                imgui.SetCursorPosX(cogX - style.ItemSpacing.x - width(warning));
                imgui.TextColored(colors.white,warning);
            end
            imgui.SameLine();
            imgui.SetCursorPosX(cogX);
            windowStyle.pushFont(global.iconFont or imgui.GetFont(), iconSize);
            local hovered = windowStyle.headerControls(cogWidth + style.ItemSpacing.x + closeWidth);
            if hovered and windowStyle.cog(ICON_FA_GEAR .. '##digSettings',colors.chocobo) then
                panel.openPage('digging');
            end
            imgui.PopFont();
            if hovered then
                imgui.SameLine();
                imgui.SetCursorPosX(closeX);
                if borderlessButton('X##dig_close') then
                    dismissed, windowUntil = mounted, 0;
                    model.pauseTimer();
                end
            end
            windowStyle.progress(remaining,itemLimit,colors.chocobo,remaining>10 and colors.white or colors.coral,5*scale);

            if ore.ore and d.showIcons~=false then itemIcon(ore.ore, iconSize); end
            imgui.TextColored(colors.gray, oreTitle);
            drawRightAligned(availability, not known and colors.gray or ore.eligible and colors.green or colors.coral);

            local flags = bit.bor(ImGuiTableFlags_NoSavedSettings, ImGuiTableFlags_BordersInnerV);
            if imgui.BeginTable('##digOre', 3, flags) then
                imgui.TableSetupColumn('Skill', ImGuiTableColumnFlags_WidthStretch, 1);
                imgui.TableSetupColumn('Weather', ImGuiTableColumnFlags_WidthStretch, 1);
                imgui.TableSetupColumn('Moon', ImGuiTableColumnFlags_WidthStretch, 1);
                imgui.TableNextRow();
                local function condition(text, met)
                    imgui.TableNextColumn();
                    local pad = math.max(0, (imgui.GetContentRegionAvail() - width(text)) / 2);
                    imgui.SetCursorPosX(imgui.GetCursorPosX() + math.floor(pad));
                    imgui.TextColored(met and colors.green or colors.coral, text);
                end
                condition(skillText, ore.skillOK);
                condition(ore.weather, ore.weatherOK);
                condition(moonText, ore.moonOK);
                imgui.EndTable();
            end

            imgui.Separator();

            imgui.TextColored(colors.gray,'Cooldown');
            drawRightAligned(digStatus,digStatus=='[Dig]' and colors.green or colors.coral);
            results.summary('##digSummary',colors.chocobo,windowAlpha,labelWidth,{
                {'Acc',accuracy,'Gross',formatNumber(grossGil)},
                {'Items',items,'Cost',formatNumber(greensCost)},
                {'Greens',greensText,'Net',formatNumber(netProfit),gilColor=results.profitColor(netProfit),
                    valueColor=greensLeft<13 and colors.coral or colors.white},
                {'Reset',reset,'Avg',average},
                {'Time',timer,'GPH',gph,gilColor=results.profitColor(hourly),running=timing,
                    toggleTimer=function()
                        timerOverride=not timing;
                        if timing then model.pauseTimer(); else model.resumeTimer(elapsed,now); end
                    end},
            });

            imgui.Separator();
            local historyVisible=showHistory and global.session.showDigResults;
            local switch,clear,toggle=windowStyle.sessionControls(showHistory,global.session.showDigResults,
                colors.chocobo,'Digging','This also resets the tracked daily find count.');
            if switch then
                showHistory,historyPage=not showHistory,nil;
                if not global.session.showDigResults then view.toggleResults(); end
            end
            if clear then
                model.resetSession();
                rows,lostRows={},{}; scroll=false;
            end
            if toggle then view.toggleResults(); end
            if historyVisible then drawHistory(d,iconSize,limit); end
            if scroll then
                windowStyle.scrollbars(colors.chocobo);
                if d.autoScroll~=false then
                    local target=model.lastDiscarded and lostRows or rows;
                    target.scrollTo=scrollTo;
                end
            end
            if showResults then scrollTo=nil; end
            rows.opacity,lostRows.opacity=windowAlpha,windowAlpha;
            results.draw(rows,'digging',iconSize,colors.chocobo,not model.lastDiscarded and model.lastItem or nil,
                '##dig_items',limit,lostRows,lostTitle,model.lastDiscarded and model.lastItem or nil);
            if scroll then imgui.PopStyleColor(4); end
            if showResults and #model.ignoredDigs > 0 then drawIgnored(); end
            priceEditorPopup.popup('digging',colors.chocobo);
        else
            model.pauseTimer();
        end
        imgui.End();
        imgui.PopFont();
    else
        if timerOverride then timerOverride=nil; end
        model.pauseTimer();
    end
end;

return view;

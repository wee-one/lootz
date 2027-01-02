local colors = const.colors;
local imgui = const.imgui;
local style = require('utils/windowstyle');
local itemIcon = require('utils/itemicons');
local treasurePool = {}
local cellPaddingX = 7.5; -- 15px between adjacent columns

local tableFlags = bit.bor(
    ImGuiTableFlags_SizingFixedFit,
    ImGuiTableFlags_NoHostExtendX,
    ImGuiTableFlags_NoSavedSettings
);

local function actionButton(label,accent)
    imgui.PushStyleVar(ImGuiStyleVar_FramePadding, {0, 0});
    imgui.PushStyleVar(ImGuiStyleVar_FrameBorderSize, 0);
    style.buttons(accent, true);
    imgui.PushStyleColor(ImGuiCol_Text, accent);
    local clicked = imgui.Button(label);
    imgui.PopStyleColor(4);
    imgui.PopStyleVar();
    imgui.PopStyleVar();
    return clicked;
end

local badgeFill={0.68,0.73,0.82,0.18};
local badgeText={0.84,0.85,0.88,1};
local function drawBadge(label,width)
    local x,y=imgui.GetCursorScreenPos();
    local height=imgui.GetFontSize();
    local draw=imgui.GetWindowDrawList();
    draw:AddRectFilled({x,y},{x+width,y+height},imgui.GetColorU32(badgeFill),height*0.22);
    local offset=math.floor((width-imgui.CalcTextSize(label))/2);
    draw:AddText({x+offset,y},imgui.GetColorU32(badgeText),label);
    imgui.Dummy({width,height});
end

local function drawPool(pool, hovered)
    local mode=global.session.ownership;
    local show=mode=='Always' or (mode=='On hover' and hovered);
    local owned=show and require('utils/ownership').read();
    local badgeWidth=2*imgui.GetFontSize();
    local counts=show and {};
    local showInv, showWinner, showPri = false, false, false;
    for index, v in ipairs(pool) do
        local entry=owned and owned[v.item.ItemId];
        local count=entry and entry.count + (entry.slip and 1 or 0);
        if count and count>0 then
            showInv=true;
            counts[index]=tostring(count);
            badgeWidth=math.max(badgeWidth,imgui.CalcTextSize(counts[index])+0.65*imgui.GetFontSize());
        end
        -- getColor also initializes priority for eligible items.
        v.color = tools.getColor(v.Name);
        if v.item.WinningLot > 0 then showWinner = true; end
        if global.session.showPri and tools.prios[v.Name] ~= nil then showPri = true; end
    end

    local columns = {};
    if hovered then table.insert(columns, 'Lot'); end
    table.insert(columns, 'Item');
    if hovered then table.insert(columns, 'Pass'); end
    if showInv then table.insert(columns, 'Own'); end
    if showWinner then table.insert(columns, 'Winner'); end
    table.insert(columns, 'Time');
    if showPri then table.insert(columns, 'Pri'); end

    -- Each layout keeps its own column widths when hover or pool contents change.
    local id = '##treasurePool_' .. table.concat(columns, '_');
    imgui.PushStyleVar(ImGuiStyleVar_CellPadding, {cellPaddingX, imgui.GetStyle().CellPadding.y});
    if not imgui.BeginTable(id, #columns, tableFlags) then
        imgui.PopStyleVar();
        return;
    end
    for _, label in ipairs(columns) do
        imgui.TableSetupColumn(label);
    end
    -- Plain text leaves header clicks available for dragging the window.
    imgui.TableNextRow();
    for _, label in ipairs(columns) do
        imgui.TableNextColumn();
        if label=='Own' then
            style.pushFont(imgui.GetFont(),style.headingSize(imgui.GetFontSize()));
            local width=imgui.CalcTextSize(label);
            badgeWidth=math.max(badgeWidth,width);
            imgui.SetCursorPosX(imgui.GetCursorPosX()+math.floor((badgeWidth-width)/2));
            imgui.TextColored(style.titleColor('pool'),label);
            imgui.PopFont();
        else
            style.heading(style.titleColor('pool'),label);
        end
    end

    local toPass = 0;
    for index, v in ipairs(pool) do
        imgui.TableNextRow();

        if hovered then
            imgui.TableNextColumn();
            if v.current.hasPassed then
                imgui.TextColored(colors.gray, '---');
            elseif v.current.hasRolled then
                imgui.TextColored(colors.white, (tools.trim(tostring(v.current.lot))));
            elseif actionButton('Lot##' .. v.slot,colors.green) then
                v.current.submitted = true;
                AshitaCore:GetPacketManager():AddOutgoingPacket(packets.outbound.treasureLot:make(v.slot));
            end
        end

        imgui.TableNextColumn();
        if global.session.showPoolIcons~=false then itemIcon(v.item.ItemId,imgui.GetFontSize()); end
        imgui.TextColored(v.color, v.Name);

        if hovered then
            imgui.TableNextColumn();
            if v.current.hasPassed then
                imgui.TextColored(colors.gray, '---');
            else
                if not v.current.hasRolled then toPass = toPass + 1; end
                if actionButton('Pass##' .. v.slot,colors.yellow) then
                    v.current.submitted = true;
                    AshitaCore:GetPacketManager():AddOutgoingPacket(packets.outbound.treasurePass:make(v.slot));
                end
            end
        end

        if showInv then
            imgui.TableNextColumn();
            if counts[index] then drawBadge(counts[index],badgeWidth); end
        end
        if showWinner then
            imgui.TableNextColumn();
            if v.item.WinningLot > 0 then
                local winner = v.item.WinningEntityName;
                if hovered then winner = winner .. ' (' .. v.item.WinningLot .. ')'; end
                imgui.Text(winner);
            end
        end

        imgui.TableNextColumn();
        local remaining = math.floor(tools.getTimeRemaining(v));
        local minutes = math.floor(remaining / 60);
        local color = remaining < 30 and colors.red or remaining < 120 and colors.yellow or colors.green;
        imgui.TextColored(color, string.format('%d:%02d', minutes, remaining % 60));

        local priority = tonumber(tools.prios[v.Name]);
        if showPri then
            imgui.TableNextColumn();
            if priority then
                imgui.TextUnformatted(global.session.priLabel[math.min(priority, 5)] or '');
            end
        end
        if priority and v.item.WinningLot == 0 then
            tools.prios[v.Name] = math.max(priority, math.abs(minutes - 5));
        end
    end
    imgui.EndTable();
    imgui.PopStyleVar();

    if hovered then
        if toPass == 0 then
            imgui.TextColored(colors.gray, 'Passed everything');
        elseif actionButton('Pass ' .. toPass .. (toPass == 1 and ' item' or ' items'),colors.yellow) then
            tools.passAll(pool);
        end
    end
end

treasurePool.window = function(pool)
    if #pool == 0 or not global.session.showPool then return; end

    local c=global.session;
    style.pushFont(imgui.GetFont(),(global.baseFontSize or imgui.GetFontSize())*(c.poolScale or c.scale));
    imgui.SetNextWindowBgAlpha(1 - (c.poolTransparency or c.transparency) / 100);
    imgui.SetNextWindowSize({0, 0}, ImGuiCond_Always);
    if imgui.Begin('poolWindow', true, ImGuiWindowFlags_NoDecoration) then
        style.heading(style.titleColor('pool'),'Treasure Pool');
        imgui.SameLine();
        style.pushFont(global.iconFont or imgui.GetFont(),imgui.GetFontSize());
        local width=imgui.CalcTextSize(ICON_FA_GEAR)+2*imgui.GetStyle().FramePadding.x;
        local hovered=style.headerControls(width);
        if hovered then
            -- Let the auto-sized window shrink again when Lot and Pass disappear.
            local start=imgui.GetCursorPosX();
            imgui.SetCursorPosX(start+math.max(0,imgui.GetContentRegionAvail()-width));
            if style.cog(ICON_FA_GEAR..'##pool_settings',style.accent('pool')) then
                require('utils/controlpanel').openPage('pool');
            end
        end
        imgui.PopFont();
        imgui.Separator();
        drawPool(pool, hovered);
    end
    imgui.End();
    imgui.PopFont();
end;

treasurePool.commands = function(args)
	if (#args == 2 and args[2]:any('pool')) then
       global.session.showPool = not global.session.showPool;
		global.manageSettings.save();
        return;
    end
    if #args == 2 and args[2]:any('pri', 'usepri') then
        global.session.showPri = not global.session.showPri;
        global.manageSettings.save();
        print('[Lootz] Priority column ' .. (global.session.showPri and 'enabled' or 'disabled'));
        return;
    end
	if (#args == 3 and (args[2]:any('pri1label'))) then
       global.session.priLabel[1] = args[3];
		global.manageSettings.save();
        return;
    end
	if (#args == 3 and (args[2]:any('pri2label'))) then
       global.session.priLabel[2] = args[3];
		global.manageSettings.save();
        return;
    end
	if (#args == 3 and (args[2]:any('pri3label'))) then
       global.session.priLabel[3] = args[3];
		global.manageSettings.save();
        return;
    end
	if (#args == 3 and (args[2]:any('pri4label'))) then
       global.session.priLabel[4] = args[3];
		global.manageSettings.save();
        return;
    end
	if (#args == 3 and (args[2]:any('pri5label'))) then
       global.session.priLabel[5] = args[3];
		global.manageSettings.save();
        return;
    end
	if (#args == 2 and (args[2]:any('poolalert'))) then
		global.session.poolAlert = not global.session.poolAlert
		global.manageSettings.save();
        print('Pool alert = ' .. tostring(global.session.poolAlert));
		return;
    end
end;
return treasurePool;

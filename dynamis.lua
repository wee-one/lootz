local dynamis = {};
local inventory = require('core/inventory');
local itemdata = require('ffxi.itemdata');
local imgui = const.imgui;
local hourglass = 4237;
local zones = {
    [39]=true, [40]=true, [41]=true, [42]=true, [134]=true, [135]=true,
    [185]=true, [186]=true, [187]=true, [188]=true,
};
local zone, expiry, lastGlass, checkedAt;
local visible = false;
local flashStart;
local green = const.colors.green;
local dimGreen = {green[1], green[2], green[3], 0.15};

local function currentZone()
    local party = AshitaCore:GetMemoryManager():GetParty();
    local id = party and party:GetMemberZone(0);
    if id ~= zone then
        zone, expiry, lastGlass, checkedAt = id, nil, nil, nil;
        flashStart = nil;
        visible = zones[id] == true;
    end
    return zones[id];
end

local function readGlass(now)
    if not inventory.ready or not inventory.totals[hourglass] then return; end
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    if not inv then return; end
    local latest;
    for slot, entry in pairs(inventory.slots) do
        if entry.id == hourglass then
            -- Extensions can change Extra without changing the cached quantity.
            local item = inv:GetContainerItem(0, slot);
            if item and item.Id == hourglass and item.Extra and #item.Extra >= 18 then
                local data = itemdata.parse(item);
                local status = (data.flags or 0) % 4;
                if data.zone == zone and data.timestamp and (status == 1 or status == 2) then
                    local t = data.timestamp;
                    -- Accept Unix or FFXI-relative seconds only for a plausible live run.
                    if t < now then t = t + itemdata.time_offset; end
                    if t > now and t <= now + 6 * 3600 then
                        latest = math.max(latest or 0, t);
                    end
                end
            end
        end
    end
    return latest;
end

local function setExpiry(t)
    if expiry and t > expiry then flashStart = os.clock(); end
    expiry = t;
end

local function clockColor(remaining,accent)
    if flashStart then
        local phase = math.floor((os.clock() - flashStart) / 0.25);
        if phase < 6 then return phase % 2 == 0 and green or dimGreen; end
        flashStart = nil;
    end
    return remaining and remaining <= 300 and const.colors.coral or accent;
end

local function refresh(now)
    local t = readGlass(now);
    if t and t ~= lastGlass then
        setExpiry(t);
        lastGlass = t;
    end
end

function dynamis.textIn(e)
    local msg = (e.message or ''):lower();
    if not msg:find('dynamis', 1, true) or not currentZone() then return; end
    msg = msg:gsub('[\030\031].', ''):gsub('%c', '');
    local minutes = msg:match('you will be expelled from dynamis in (%d+) minute')
        or msg:match('time remaining in dynamis:%s*(%d+) minute');
    -- Extension messages trigger a read. The hourglass supplies the new expiry.
    local extended = msg:find('your stay in dynamis has been extended', 1, true)
        or msg:find('time allowed in dynamis has been extended', 1, true);
    if not minutes and not extended then return; end
    local now = os.time();
    refresh(now);
    if minutes then
        local estimate = now + tonumber(minutes) * 60;
        -- Keep second-level precision when a rounded warning agrees.
        if not expiry or math.abs(expiry - estimate) >= 60 then setExpiry(estimate); end
    end
end

function dynamis.visible()
    currentZone();
    return visible;
end

function dynamis.commands(args)
    if #args == 2 and args[2]:lower() == 'dyna' then
        currentZone();
        visible = not visible;
    end
end

function dynamis.window()
    local now = os.time();
    if now ~= checkedAt then
        if currentZone() then refresh(now); end
        checkedAt = now;
    end
    if not visible then return; end
    local remaining = expiry and math.max(0, expiry - now);
    local text = remaining and string.format('%02d:%02d:%02d', math.floor(remaining / 3600),
        math.floor(remaining / 60) % 60, remaining % 60) or '--:--:--';
    local style = require('utils/windowstyle');
    local c = global.session;
    local flags = bit.bor(ImGuiWindowFlags_NoDecoration, ImGuiWindowFlags_AlwaysAutoResize);
    style.pushFont(imgui.GetFont(), (global.baseFontSize or imgui.GetFontSize()) * (c.dynamisScale or c.scale));
    imgui.PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0);
    imgui.PushStyleVar(ImGuiStyleVar_WindowRounding, 8);
    imgui.SetNextWindowBgAlpha(1 - (c.dynamisTransparency or 100) / 100);
    if imgui.Begin('dynamisWindow', true, flags) then
        local color=clockColor(remaining,style.accent('dynamis'));
        style.heading(color, 'Dynamis');
        imgui.SameLine();
        imgui.TextColored(color, text);
    end
    imgui.End();
    imgui.PopStyleVar(2);
    imgui.PopFont();
end

return dynamis;

-- Prices are installation-wide. Counts stay in Ashita's character profiles.
local data = {};
local prices = require('utils/itemprices');
local root, active;
local others, nextProfiles = {}, 0;
data.price = prices.get;
data.refreshPrices = prices.refresh;

-- Older profiles retain successful digs across resets, but only the latest
-- session's misses. Its greens already include that session's successes.
local function initialGreens(d, successes)
    return math.max(d.greens or 0, math.max(successes, d.success or 0) + (d.fail or 0));
end

local numericFields = {greens=true, greensAllTime=true, greensCost=true, success=true, fail=true};

-- Read only the fields Ashita serializes for digging. No other character's
-- settings file is executed or modified.
local function readProfile(path, legacy)
    local file = io.open(path, 'r');
    if not file then return; end
    local profile = { catalog={}, items={} };
    local names = {};
    for line in file:lines() do
        local key, field, value = line:match('^settings%["digCatalog"%]%["([^"]+)"%]%["(%w+)"%] = (.-);$');
        if key then
            key = key:lower();
            if field == 'count' and (tonumber(value) or 0) > 0 then
                profile.catalog[key] = tonumber(value);
            elseif field == 'name' then
                names[key] = value:match('^"(.*)"$');
            elseif field == 'price' and legacy and not legacy[key] then
                legacy[key] = tonumber(value);
            end
        elseif line:find('settings["digging"]', 1, true) == 1 then
            local name, count = line:match('^settings%["digging"%]%["items"%]%["([^"]+)"%] = (%d+);$');
            if name then
                local k = name:lower();
                profile.items[k] = (profile.items[k] or 0) + tonumber(count);
                names[k] = names[k] or name;
            else
                local field, value = line:match('^settings%["digging"%]%["(%w+)"%] = (%d+);$');
                if numericFields[field] then
                    profile[field] = tonumber(value);
                elseif not profile.date then
                    profile.date = line:match('^settings%["digging"%]%["lastDate"%] = "([^"]+)";$');
                end
            end
        elseif line:find('settings["digCatalog"] =', 1, true) == 1 then
            profile.hasCatalog = true;
        end
    end
    file:close();
    profile.names = names;
    if not profile.hasCatalog then profile.catalog = profile.items; end
    if profile.greensAllTime == nil then
        local successes = 0;
        for _, count in pairs(profile.catalog) do successes = successes + count; end
        profile.greensAllTime = initialGreens(profile, successes);
    end
    return profile;
end

local function refreshProfiles(legacy)
    local folders = ashita.fs.get_directory(root) or {};
    table.sort(folders);
    local profiles = {};
    for _, folder in ipairs(folders) do
        if folder:match('^%a+_%d+$') and folder:lower() ~= active then
            local profile = readProfile(root .. folder .. '\\settings.lua', legacy);
            if profile then profiles[#profiles+1] = profile; end
        end
    end
    others = profiles;
    nextProfiles = os.time() + 5;
end

function data.load()
    local path = global.manageSettings.settings_path():gsub('[/\\]+$', '');
    local folder;
    root, folder = path:match('^(.*[/\\])([^/\\]+)$');
    active = folder:lower();
    local legacy, successes = {}, 0;
    for key, entry in pairs(global.session.digCatalog or {}) do
        successes = successes + entry.count;
        if entry.price ~= nil then legacy[key] = entry.price; end
    end
    refreshProfiles(legacy);
    prices.load(root, legacy);
    for key in pairs(global.session.digCatalog or {}) do prices.observe(key, 'digging'); end
    local d = global.session.digging;
    if d.greensAllTime == nil then
        d.greensAllTime = initialGreens(d, successes);
        return true;
    end
    return false;
end

function data.otherProfiles()
    if os.time() >= nextProfiles then refreshProfiles(); end
    return others;
end

-- The catalog belongs to the character, outside the resettable session.
local function add(name, count)
    local catalog = global.session.digCatalog;
    local key = name:lower();
    if not catalog[key] then
        catalog[key] = T{ name = name, count = 0 };
    end
    local entry = catalog[key];
    entry.name = name;
    entry.count = entry.count + count;
end

function data.loadCatalog(defaults)
    local migrated = data.load();
    if global.session.digCatalog then
        if migrated then global.manageSettings.save(); end
        return;
    end
    global.session.digCatalog = T{};
    for key in pairs(defaults) do
        add(key:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest; end), 0);
    end
    for name, count in pairs(global.session.digging.items) do
        if count > 0 then add(name, count); end
    end
    global.manageSettings.save();
end

function data.record(name)
    prices.observe(name, 'digging');
    add(name, 1);
end

function data.value(name, defaults)
    local key = name:lower();
    return data.price(key) or defaults[key] or 0;
end

return data;

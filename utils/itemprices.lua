local catalog = require('utils/itemcatalog');
local prices = {catalog=catalog, digging={}};
local root, path, nextRead;
local saved = {};

for key, item in pairs(catalog) do
    if item.digging then prices.digging[key] = item.price; end
end

local function read(filename, consume)
    local file = io.open(filename, 'r');
    if not file then return; end
    for line in file:lines() do consume(line); end
    file:close();
end

local function append(key, value)
    if not path or key == '' or key:find('[\r\n\t]') then return false; end
    local file = io.open(path, 'a');
    if not file then return false; end
    local written = file:write(key .. '\t' .. value .. '\n');
    local closed = file:close();
    return written and closed;
end

local function mark(key, hobby)
    catalog[key] = catalog[key] or {};
    catalog[key][hobby] = true;
end

function prices.observe(name, hobby)
    local key = name:lower();
    if key == '' or (catalog[key] and catalog[key][hobby]) then return; end
    mark(key, hobby);
    if not append(key, hobby) then print('[Lootz] Could not save availability for ' .. name); end
end

function prices.refresh()
    if not path or os.time() < nextRead then return; end
    nextRead = os.time() + 3;
    read(path, function(line)
        local key, value = line:match('^([^\t]+)\t([^\t]+)$');
        if value == 'digging' or value == 'helm' or value == 'fishing' or value == 'crafting' then
            mark(key, value);
        elseif value == '-' or tonumber(value) then
            -- Keep reset markers so a reload never resurrects an old override.
            saved[key] = value ~= '-' and math.floor(tonumber(value)) or false;
        end
    end);
end

function prices.get(name, hobby)
    local key = name:lower();
    local item = catalog[key];
    if saved[key] then return saved[key]; end
    if not item then return nil; end
    return (hobby == 'fishing' and item.fishingPrice) or item.price;
end

function prices.custom(name)
    return type(saved[name:lower()]) == 'number';
end

function prices.save(name, value)
    local key = name:lower();
    if value then value=math.floor(value); end
    if not append(key, value and string.format('%d', value) or '-') then return false; end
    saved[key] = value or false;
    return true;
end

local function import(key, value, hobby)
    prices.observe(key, hobby);
    if saved[key] == nil and not prices.save(key, value) then
        saved[key] = value;
        print('[Lootz] Could not import price for ' .. key);
    end
end

-- Digging loads first. Import its shared edits before older profile prices.
function prices.load(folder, legacy)
    root, path, nextRead = folder, folder .. 'itemprices.tsv', 0;
    saved = {};
    prices.refresh();
    local edits = {};
    read(root .. 'digprices.tsv', function(line)
        local key, value = line:match('^([^\t]+)\t(%d+)$');
        if key then edits[key:lower()] = tonumber(value); end
    end);
    for key, value in pairs(edits) do import(key, value, 'digging'); end
    for key, value in pairs(legacy or {}) do import(key:lower(), value, 'digging'); end
end

function prices.loadHelm(folder, resolve)
    if root ~= folder then prices.load(folder); end
    -- Replay resets per activity, then pick the most recent surviving edit.
    local scopes, index = {}, 0;
    read(root .. 'helmprices.tsv', function(line)
        local scope, id, value = line:match('^(%a+)\t(%d+)\t([%d%-]+)$');
        if not id then
            scope = 'all';
            id, value = line:match('^(%d+)\t([%d%-]+)$');
        end
        if not id then return; end
        index = index + 1;
        scopes[id] = scopes[id] or {};
        scopes[id][scope] = tonumber(value) and {index=index, value=tonumber(value)};
    end);
    for id, edits in pairs(scopes) do
        local latest = {index=0};
        for _, edit in pairs(edits) do
            if edit.index > latest.index then latest = edit; end
        end
        if latest.value then
            local name = resolve(tonumber(id));
            if name ~= 'Item #' .. id then import(name:lower(), latest.value, 'helm'); end
        end
    end
end

return prices;

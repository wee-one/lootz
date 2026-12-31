-- Optional features return a table of callbacks. Only top-level Lua files
-- and immediate subfolders with init.lua are entry points.
local modules = {};
local active, loaded = {}, {};
local root = addon.path:gsub('[/\\]+$', '') .. '\\modules\\';

local function loadModule(name)
    local key = name:lower();
    if loaded[key] then return; end
    local ok, feature = pcall(require, 'modules/' .. name);
    if not ok or type(feature) ~= 'table' then
        print(('[Lootz] Skipped %s (%s)'):format(name, ok and 'expected a module table' or tostring(feature)));
        return;
    end
    local module = {name=name, feature=feature};
    loaded[key] = module;
    active[#active+1] = module;
end

local function discover()
    if not ashita.fs.exists(root) then return; end
    -- Ashita uses a regular expression for files. Query folders separately.
    local files = ashita.fs.get_directory(root, '.*\\.[lL][uU][aA]$', false) or {};
    table.sort(files);
    for _, entry in ipairs(files) do
        local name = entry:match('^([^/\\]+)%.[lL][uU][aA]$');
        if name then loadModule(name); end
    end
    local folders = ashita.fs.get_directory(root) or {};
    table.sort(folders);
    for _, entry in ipairs(folders) do
        if not entry:lower():match('%.lua$') and entry ~= '.' and entry ~= '..' and not entry:find('[/\\]')
            and ashita.fs.exists(root .. entry .. '\\init.lua') then
            loadModule(entry .. '/init');
        end
    end
end

local function checkCommand(args)
    local key = (args[2] or ''):lower();
    if key == 'modules' then
        print('[Lootz] Modules in ' .. root);
        if #active == 0 then print('[Lootz] No modules loaded.'); end
        for _, module in ipairs(active) do
            print('[Lootz] ' .. module.name .. (module.feature and ' loaded' or ' disabled'));
        end
        return;
    end
    if not key:match('^[%w_-]+$') then return; end
    local module = loaded[key] or loaded[key .. '/init'];
    if module then
        if not module.feature then print('[Lootz] ' .. key .. ' is disabled after an error.'); end
    elseif ashita.fs.exists(root .. key .. '.lua') then
        loadModule(key);
    elseif ashita.fs.exists(root .. key .. '\\init.lua') then
        loadModule(key .. '/init');
    end
end

function modules.dispatch(event, ...)
    if event == 'commands' then
        local ok, err = pcall(checkCommand, ...);
        if not ok then print('[Lootz] Module lookup failed (' .. tostring(err) .. ')'); end
    end
    for _, module in ipairs(active) do
        local callback = module.feature and rawget(module.feature, event);
        if callback then
            local ok, err = pcall(callback, ...);
            if not ok then
                module.feature = nil;
                print(('[Lootz] Disabled %s after %s failed (%s)'):format(module.name, event, tostring(err)));
            end
        end
    end
end

local ok, err = pcall(discover);
if not ok then print('[Lootz] Module discovery failed (' .. tostring(err) .. ')'); end
return modules;

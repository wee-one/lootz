require('common');

local global = {};

global.valueColors = {'gray','green','blue','purple','gold'};
local defaults = {gray=299,green=2499,blue=4999,purple=9999};

function global.valueLimits(saved)
    local limits, minimum = T{}, 1;
    for i,key in ipairs(global.valueColors) do
        if key=='gold' then break; end
        local value = math.floor(tonumber(saved and saved[key]) or defaults[key]);
        limits[key] = math.max(minimum,math.min(value,2147483647-(4-i)));
        minimum = limits[key]+1;
    end
    return limits;
end

global.defaultConfig = T{
    valueLimits = global.valueLimits(),
    scale = 1,
    scrollItems = true,
    visibleItems = 10,
    sortOrders = T{},
    ownership = 'Always',
    font = 'Ashita',
    transparency = 15,
    pinFishing = false,
    crafting = T{showIcons=true,scrollItems=true,visibleItems=10,showResults=true,autoShow=true,levels=T{},history=T{}},
    includeCrafting = true,
    fishing = T{showIcons=true,scrollItems=true,visibleItems=10,showResults=true},
    sessionState = T{},
    poolHistoryState = T{},
    showSummary = true,
    showPool = true,
    showPri = false,
    hideCommon = false,
	showDigResults = true,
    showDrops = true,
    showStealTimer = true,
    showMugTimer = true,
    showSessionIcons = true,
    showPoolIcons = true,
    showHistoryIcons = true,
    showChestTimer = true,
    chestUnlocks = T{},
    showFarmList = true,
    farmTerms = T{},
    showObtained = true,
    showStolen = true,
    showGil = true,
    includeDigging = true,
    includeHelm = true,
    includeFishing = true,
    priLabel = T{ '1', '2', 'FL', 'FL', 'FL' },
    poolVolume = 100,
    obtainVolume = 100,
    stealVolume = 100,
    poolAlert = true,
    stealAlert = true,
    obtainAlert = true,
    digging = T{
        neverShow = false,
        activeSeconds = 0,
        history = T{},
        showIcons = true,
        level = 0,
        fail = 0,
        success = 0,
        greens = 0,
        items = T{},
    },
};

global.manageSettings = require('settings');
function global.loadProfile(config)
    config.valueLimits=global.valueLimits(config.valueLimits);
    if config.ownership=='Off' then config.ownership='Never'; end
    if config.ownership=='Inline' or not config.ownership then config.ownership='Always'; end
    local function clamp(value)
        if value then return math.max(0.1,math.min(2,value)); end
    end
    config.scale=clamp(config.scale) or 1;
    config.poolScale=clamp(config.poolScale);
    config.sessionScale=clamp(config.sessionScale);
    config.dynamisScale=clamp(config.dynamisScale);
    if config.digging then config.digging.windowScale=clamp(config.digging.windowScale); end
    for name,value in pairs(config.fontScales or {}) do config.fontScales[name]=clamp(value); end
    global.session=config;
end
global.loadProfile(global.manageSettings.load(global.defaultConfig));

if (global.session.digging.items == nil) then
    global.session.digging.items = T{};
end

global.save = function()
    global.manageSettings.save();
end;

return global;

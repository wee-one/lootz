local help = {};
local ui, colors = const.imgui, const.colors;
local style = require('utils/windowstyle');

local function section(title)
    ui.Separator();
    style.heading(style.emberText,title);
end

local function command(args,description)
    ui.TextColored(colors.white,'/lootz'..(args=='' and '' or ' '..args));
    ui.TextWrapped(description);
end

function help.draw()
    ui.TextWrapped('Lootz tracks the treasure pool, loot history and session earnings. Session brings together drops, gil, stolen items and results from Digging, HELM, Crafting and Fishing.');
    command('', 'Open or close settings. /lootz settings also works.');
    command('help', 'Open this command reference.');
    command('modules', 'List optional modules and their status.');
    command('reset', 'Clear Session and Pool History, and pause saved watch terms.');
    command('scale [number]', 'Use a multiplier from 0.1 to 2. In settings, type a percentage from 10 to 200 beside the slider.');

    section('Windows');
    command('session', 'Show or hide Session when populated. /lootz drops also works.');
    ui.TextWrapped('Session shows live Steal and Mug cooldowns. The numbers beside Steal and Mug count successful and failed attempts since the last session reset.');
    command('pool', 'Show or hide the treasure pool.');
    ui.TextWrapped('Treasure pool > Inventory Count Display controls the Own column. Choose Never, Always, or On hover to show it when the pool expands. The count includes copies in bags plus one for an item on a storage slip.');
    command('history', 'Show or hide the history of items that entered the pool.');
    command('common', 'Show or hide common items in pool history.');
    command('dyna', 'Show or hide the Dynamis timer until you change zones.');
    command('digwindow', 'Show Digging for five minutes or hide it early.');
    command('digresults', 'Show or hide individual digging results.');
    ui.TextWrapped('In Crafting, Digging, Fishing, and HELM, use the clock to open History and the list to return to Results. Single chevrons move one page. Double chevrons jump to the newest or oldest entries. Use the eye to show or hide the panel, the trash can to clear the session, and the button beside Time to pause or resume.');
    ui.TextWrapped('Digging keeps the last 1,000 finds, skill-ups and items lost to a full bag. Misses are excluded. Resetting the session keeps this history.');
    command('craftwindow', 'Show or close the Crafting window. Right-click an output or material to edit its price.');
    command('craftsettings', 'Open Crafting settings.');
    command('fishwindow', 'Show or close the Fishing session window.');
    command('fishsettings', 'Open Fishing settings.');
    command('digsettings', 'Open Digging settings.');
    command('helm', 'Show or hide HELM.');
    command('helm settings', 'Open HELM settings.');
    ui.TextWrapped('Set retention separately in Session, Treasure pool (Pool History), HELM, Crafting and Fishing. Reset on close clears on logout or addon unload, including reload. Timed sessions expire after the selected hours without activity, including time offline. Closing a window preserves the session. Digging keeps elapsed time until the daily reset or a manual reset.');
    ui.TextWrapped('Using a HELM tool starts its activity timer. Set tool costs under HELM > General. GPH uses net gil and the active time for that activity.');

    section('Watch and alerts');
    ui.TextWrapped('Manage watch terms in Session settings. Watch shows matching items as pool entries / obtained. Obtained lists each item by name. Alerts still work for hidden results.');
    command('watch wind_cluster', 'Toggle a watch. Use underscores for spaces.');
    command('watch add wind_cluster', 'Save and enable a watch.');
    command('watch remove wind_cluster', 'Delete a saved watch.');
    command('poolAlert', 'Toggle the sound when watched items enter the treasure pool.');
    command('obtainAlert', 'Toggle the sound when watched items enter your inventory.');
    command('stealAlert', 'Toggle the sound when Steal is ready.');

    section('Treasure pool priorities');
    ui.TextWrapped('Priority labels help distribute relic armor in Dynamis. The label changes every minute. Edit the five labels in Treasure pool settings or use the commands below.');
    command('pri', 'Show or hide the priority column. /lootz usepri also works.');
    for i=1,5 do command('pri'..i..'label [text]', 'Set the label for priority '..i..'.'); end
    ui.TextWrapped('For example, /lootz pri3label 65+ changes the default order to 1 > 2 > 65+ > FL > FL.');

    section('Item colors');
    ui.TextColored(colors.green,"Keys, Kindred's Seals and Beastmen's Seals");
    ui.TextColored(colors.blue,'Relic armor');
    ui.TextColored(colors.darkRed,'Hydra gear');
    ui.TextColored(colors.purple,'Currency');
    ui.TextColored(colors.gold,'Hundred pieces');
    ui.TextColored(colors.orange,'Watched items');
end

return help;

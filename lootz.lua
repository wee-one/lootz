addon.name    = 'lootz';
addon.author  = 'Weeone';
addon.version = 'Build 2027.01.02.0';

require('common');
const       = require('core/const');
global      = require('core/global');
packets     = require('utils/packets');
local inventory = require('core/inventory');
local dynamis = require('dynamis');

-- Helpers & Modules
tools       = require('core/tools');
pool        = require('pool');
fishing     = require('fishing/init');
crafting    = require('crafting/init');
digging     = require('digging/init');
session     = require('session');
poolHistory = require('poolhistory');
local helm = require('helm/init');
local modules = require('utils/modules');
local panel = require('utils/controlpanel');
local runBaseCommand;

local sessionState=require('utils/sessionstate');
sessionState.load();

ashita.events.register('load', 'load_cb', function()
    inventory.resync();
    session.seedPool();
    session.updateRecasts();
    panel.loadFonts();
    modules.dispatch('load');
    print('[Lootz] Type /lootz to open settings or individual views.');
end);

ashita.events.register('unload', 'lootz_save_sessions', function()
    digging.pauseTimer();
    fishing.update();
    crafting.update();
    sessionState.update(true);
end);

ashita.events.register('d3d_present', 'present_cb', function()
    sessionState.update();
    fishing.update();
    crafting.update();
    digging.inventoryChanged(inventory.update());
    digging.update();
    local hidden=tools.hideWindows();
    helm.update(hidden);
    modules.dispatch('update');
    if hidden then digging.pauseTimer(); return; end
    panel.beginFrame();
    panel.draw(runBaseCommand, helm, dynamis);
    session.window();
    local treasure = tools.getTreasurePool();
    pool.window(treasure);
    modules.dispatch('treasurePool', treasure);
    poolHistory.window();
    fishing.window();
    crafting.window();
    digging.window();
    helm.window();
    dynamis.window();
    modules.dispatch('window');
    panel.endFrame();
end);

ashita.events.register('text_in', 'Lootz_HandleText', function(e)
    if (string.match(e.message, '1%] ') or string.match(e.message, '2%] ') or string.match(e.message, '> ')) then
        local duration=require('utils/chest').discern(e.message);
        if duration then
            local hint={message='You discern the illusion will remain for '..duration,
                mode=e.mode or 0,injected=e.injected,filtered=true};
            session.textIn(hint);
            modules.dispatch('textIn',hint);
        end
        return;
    end
    dynamis.textIn(e);
    session.textIn(e);
    fishing.textIn(e);
    digging.textIn(e);
    helm.textIn(e);
    modules.dispatch('textIn', e);
end);

ashita.events.register('packet_in', 'packet_in_cb', function(e)
    local changes = inventory.packetIn(e);
    digging.inventoryChanged(changes);
    session.packetIn(e, changes);
    fishing.packetIn(e, changes);
    crafting.packetIn(e);
    digging.packetIn(e);
    helm.packetIn(e);
    modules.dispatch('packetIn', e);
end);

ashita.events.register('packet_out', 'packet_out_cb', function(e)
    session.packetOut(e);
    fishing.packetOut(e);
    crafting.packetOut(e);
    digging.packetOut(e);
    helm.packetOut(e);
    modules.dispatch('packetOut', e);
end);

runBaseCommand = function(args)
    dynamis.commands(args);
    fishing.commands(args);
    crafting.commands(args);
    digging.commands(args);
    helm.commands(args);
    pool.commands(args);
    poolHistory.commands(args);
    session.commands(args);

    if (#args == 2 and args[2]:any('reset')) then
        sessionState.reset();
        return;
    end

    if (#args == 3 and args[2]:any('scale')) then
        local newScale = args[3]:number();
        if (newScale ~= nil and newScale > 0) then
            global.session.scale = math.max(0.1,math.min(2,newScale));
            global.save();
        end
        return;
    end

    if (#args == 3 or #args == 4) and args[2]:any('watch', 'farm') then
        local action = #args == 3 and 'toggle' or args[3]:lower();
        local term = args[#args]:gsub('[_%s]+', ' '):match('^%s*(.-)%s*$');
        if term == '' then return; end
        local terms = global.session.farmTerms;
        for i, watch in ipairs(terms) do
            if watch.name:lower() == term:lower() then
                if action == 'remove' then table.remove(terms, i);
                elseif action == 'toggle' then watch.enabled = not watch.enabled;
                elseif action == 'add' and not watch.enabled then watch.enabled = true;
                else return; end
                sessionState.watchChanged();
                return;
            end
        end
        if action == 'toggle' or action == 'add' then
            table.insert(terms, T{name=term, enabled=true});
            sessionState.watchChanged();
        end
    end
end

ashita.events.register('command', 'command_cb', function(e)
    local args = e.command:args();
    if args[1] ~= '/lootz' then return; end
    if #args == 2 and args[2]:lower() == 'help' then
        panel.openPage('help');
        return;
    end
    if #args == 1 or (#args == 2 and args[2]:lower() == 'settings') then
        panel.toggle();
        return;
    end
    modules.dispatch('commands', args);
    runBaseCommand(args);
end);

local profile = global.manageSettings.settings_path();
global.manageSettings.register('settings', 'settings_update', function(s)
    if (s ~= nil) then
        local nextProfile = global.manageSettings.settings_path();
        local changed=profile~=nextProfile;
        profile=nextProfile;
        global.loadProfile(s);
        if changed then
            fishing.changeProfile();
            crafting.changeProfile();
            sessionState.load();
        end
        digging.loadSettings();
    end
end);

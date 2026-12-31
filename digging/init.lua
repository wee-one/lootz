local model = require('digging/model');
local tracker = require('digging/tracker');
local view = require('digging/view');
local digSettings = require('digging/settings');
local data = require('digging/data');
local panel = require('utils/controlpanel');

-- Keep the existing public session fields available to Lootz and other addons.
local digging = setmetatable({
    packetIn = tracker.packetIn,
    packetOut = tracker.packetOut,
    inventoryChanged = tracker.inventoryChanged,
    textIn = tracker.textIn,
    update = tracker.update,
    window = view.window,
    visible = view.visible,
    valueColor = view.valueColor,
}, {__index = model});

function model.onReset(profileChanged)
    tracker.reset(profileChanged);
    view.reset(profileChanged);
end
model.onHistory = view.followHistory;
model.onItem = view.followItem;
tracker.onStart = view.onStart;
tracker.onPurchase = view.onPurchase;
tracker.onZone = view.onZone;

model.loadSettings();

function digging.drawSettings(windowButton)
    model.checkDailyReset();
    data.refreshPrices();
    digSettings.draw(model,windowButton);
end

digging.commands = function(args)
    if #args == 2 and args[2]:any('digsettings') then
        panel.openPage('digging');
        return;
    end
    if #args == 2 and args[2] == 'digdebug' then
        local digDebug = tracker.toggleDebug();
        print('[Lootz] Dig debug ' .. (digDebug and 'on' or 'off'));
        return;
    end
    if (#args == 3 and args[2]:any('diggingskill')) then
        local lvl = tonumber(args[3]);
        if (lvl ~= nil) then
            model.setSkill(lvl);
            print('Digging skill set to ' .. tostring(lvl));
        end
        return;
    end
    if args[2] and args[2]:any('digreset') then
        if #args==3 and args[3]:lower()=='confirm' then
            model.resetSession();
        else
            print('[Lootz] Clear Digging session and tracked daily find count? Type /lootz digreset confirm.');
        end
        return;
    end

    if (#args == 2 and args[2]:any('digresults')) then
        view.toggleResults();
        print('Show dig results set to: ' .. tostring(global.session.showDigResults));
    end

	if (#args == 2 and args[2]:any('digwindow')) then
        view.toggleWindow();
    end

end;

return digging;

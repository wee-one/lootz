local model = require('fishing/model');
local tracker = require('fishing/tracker');
local view = require('fishing/view');
local settings = require('fishing/settings');
local fishing = {
    packetIn=tracker.packetIn, packetOut=tracker.packetOut, textIn=tracker.textIn,
    window=view.draw, drawSettings=settings.draw,
};

fishing.update=model.update;
function fishing.visible() return model.visible; end

function fishing.changeProfile()
    tracker.zone();
    model.load();
    view.reset();
end

function fishing.commands(args)
    if #args ~= 2 then return; end
    local command = args[2]:lower();
    if command == 'fishwindow' then
        if model.visible then model.close(); else model.visible=true; end
    elseif command == 'fishsettings' then
        require('utils/controlpanel').openPage('fishing');
    end
end

return fishing;

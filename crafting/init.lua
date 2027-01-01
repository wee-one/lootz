local model=require('crafting/model');
local tracker=require('crafting/tracker');
local view=require('crafting/view');
local crafting={
    packetIn=tracker.packetIn,packetOut=tracker.packetOut,update=model.update,
    window=view.draw,drawSettings=require('crafting/settings').draw,
};

function crafting.visible() return model.visible; end

function crafting.changeProfile()
    tracker.reset();
    model.load();
    view.reset();
end

function crafting.commands(args)
    if #args~=2 then return; end
    local command=args[2]:lower();
    if command=='craftwindow' or command=='crafting' then
        if model.visible then model.close(); else model.visible=true; end
    elseif command=='craftsettings' then
        require('utils/controlpanel').openPage('crafting');
    end
end

return crafting;

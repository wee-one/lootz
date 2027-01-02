local tracker=require('helm/tracker');
local model=require('helm/model');
local view=require('helm/view');
local panel=require('utils/controlpanel');
local autoVisible=false;
local function visible()
    return model.config.mode=='show' or autoVisible;
end
local function show(a)
    view.key=a.key;
    autoVisible=true;
    if a.ms then
        model.startTimer(a.key);
        a.actionTime=model.config.lastAction;
    end
end
local function finish(attempt)
    model.record(attempt);
    if attempt.outcome=='success' then
        tools.addObtainHistory(model.name(attempt.item),'helm',nil,attempt.item,1,
            tracker.activities[attempt.key].title);
    end
end
local observer=tracker.new({start=show,finish=finish});
local helm={visible=visible};
function helm.packetOut(e) observer.packetOut(e); end
function helm.packetIn(e)
    observer.packetIn(e);
    if e.id==0x00A or e.id==0x00B then
        model.leaveNode();
        autoVisible=false;
        model.stopTimer(true);
    end
end
function helm.textIn(e) observer.textIn(e); end
function helm.update(hidden)
    model.expire();
    observer.update();
    model.checkpoint();
    if not visible() then model.stopTimer(true);
    elseif hidden then model.pauseTimer();
    else model.resumeTimer(); end
end
function helm.activity() return view.key; end
function helm.drawSettings(windowButton)
    model.refresh();
    view.drawSettings(windowButton);
end
function model.changed()
    model.leaveNode();
    autoVisible=false;
    view.reset();
    observer=tracker.new({start=show,finish=finish});
end
function helm.commands(args)
    local name=(args[2] or ''):lower();
    if name~='helm' then return; end
    local cmd=(args[3] or ''):lower();
    if cmd=='settings' then panel.openPage('helm'); return; end
    if cmd=='' then cmd=visible() and 'hide' or 'show'; end
    if tracker.activities[cmd] then view.key=cmd; cmd='show'; end
    if cmd=='hide' then autoVisible=false; cmd='auto'; end
    if cmd=='show' or cmd=='auto' then
        model.config.mode=cmd;
        if not visible() then model.stopTimer(); end
        model.save();
    else print('[Lootz] /lootz helm [show | auto | hide | settings | harvesting | excavation | logging | mining]'); end
end
function helm.window()
    if not visible() then return; end
    model.refresh();
    if view.draw() then
        autoVisible=false;
        model.stopTimer();
        model.config.mode='auto';
        model.save();
    end
end
ashita.events.register('unload','lootz_helm_flush',function()
    observer.finish('unload');
    model.stopTimer();
    model.save();
end);
return helm;

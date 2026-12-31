-- Keep transient rates out of retained activity sessions.
local states=setmetatable({}, {__mode='k'});
local rate={};

local function state(session)
    if not states[session] then states[session]={}; end
    return states[session];
end

function rate.calculate(session,net,elapsed)
    local s=state(session);
    if s.net~=net or elapsed-s.at>=10 or (not s.target and elapsed>0) then
        s.net,s.at=net,elapsed;
        s.target=elapsed>0 and math.floor(net*3600/elapsed) or nil;
    end
    return s.target;
end

function rate.display(session,target)
    local s=state(session);
    local goal=target or 0;
    if not s.shown or math.abs(goal-s.shown)<1 then
        s.shown=goal;
    else
        s.shown=s.shown+(goal-s.shown)*0.10;
    end
    return math.floor(s.shown+0.5);
end

function rate.reset(session)
    if session then states[session]=nil; end
end

return rate;

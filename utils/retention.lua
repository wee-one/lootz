-- Keep the original HELM mode names in saved character profiles.
local retention={};
local modes={
    {'Until unload','Reset on close'},
    {'Indefinite','Keep indefinitely'},
    {'Timed','Reset after inactivity'},
};

function retention.keep(c)
    return c.retention=='Indefinite' or c.retention=='Timed';
end

function retention.expired(c,now)
    return c.retention=='Timed' and c.lastAction and
        (now or os.time())-c.lastAction>=3600*(c.retentionHours or 4);
end

function retention.set(c,mode,hours)
    c.retention=mode;
    c.retentionHours=math.max(1,math.floor(hours or c.retentionHours or 4));
    if mode=='Timed' and not c.lastAction then c.lastAction=os.time(); end
end

local drafts=setmetatable({}, {__mode='k'});
function retention.draw(c,save)
    local ui=const.imgui;
    local current=c.retention or 'Until unload';
    local label=modes[1][2];
    for _,option in ipairs(modes) do
        if current==option[1] then label=option[2]; end
    end
    ui.SetNextItemWidth(math.min(ui.GetContentRegionAvail(),16*ui.GetFontSize()));
    if ui.BeginCombo('##retention',label) then
        for _,option in ipairs(modes) do
            if ui.Selectable(option[2],current==option[1]) and current~=option[1] then
                drafts[c]=nil;
                retention.set(c,option[1]);
                save();
            end
        end
        ui.EndCombo();
    end
    if c.retention=='Timed' then
        ui.TextWrapped('Hours since last activity, including time offline');
        local hours={drafts[c] or c.retentionHours or 4};
        ui.SetNextItemWidth(9*ui.GetFontSize());
        if ui.InputInt('##retention_hours',hours,1,5) then drafts[c]=hours[1]; end
        if ui.IsItemDeactivatedAfterEdit() and drafts[c] then
            retention.set(c,'Timed',drafts[c]);
            drafts[c]=nil;
            save();
        end
    elseif c.retention~='Indefinite' then
        ui.TextWrapped('Resets on logout, unload or reload. Hiding the window keeps the session.');
    end
end

return retention;

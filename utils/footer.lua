local footer = {};

-- Reserve a footer outside the scrollable body of a fixed-size window.
function footer.beginBody(flags)
    local ui = const.imgui;
    local height = ui.GetFrameHeight() + ui.GetStyle().ItemSpacing.y;
    ui.BeginChild('##lootz_body', {0, -height}, 0, flags or 0);
end

function footer.closeButton()
    local ui = const.imgui;
    local width = math.max(5 * ui.GetFontSize(), ui.CalcTextSize('Close') + 2 * ui.GetStyle().FramePadding.x);
    local offset = ui.GetContentRegionAvail() - width;
    ui.SetCursorPosX(ui.GetCursorPosX() + math.max(0, offset));
    return ui.Button('Close', {width, 0});
end

function footer.endBody()
    const.imgui.EndChild();
    return footer.closeButton();
end

return footer;

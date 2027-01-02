local ui,colors=const.imgui,const.colors;
local accent;
local model=require('crafting/model');
local style=require('utils/windowstyle');
local results=require('utils/results');
local icon=require('utils/itemicons');
local inventory=require('core/inventory');
local prices=require('utils/itemprices');
local editor=require('utils/priceeditor');
local view={};
local history,page;

function view.reset()
    history,page=false,nil;
end

local function number(n)
    local s=tostring(math.floor(math.abs(n)));
    return (n<0 and '-' or '')..(s:reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,',''));
end

local function header(size,c)
    if c.showIcons~=false then
        local active=model.active;
        local last=model.lastResult();
        local crystal=active and active.recipe and active.recipe.crystal or last and last.inputs[1] and last.inputs[1].id;
        icon(crystal or 4098,size);
    end
    style.heading(accent,'Crafting');
    local layout=ui.GetStyle();
    local width=size+ui.CalcTextSize('X')+4*layout.FramePadding.x+layout.ItemSpacing.x;
    ui.SameLine();
    ui.SetCursorPosX(ui.GetWindowWidth()-layout.WindowPadding.x-width);
    if style.headerControls(width) then
        style.pushFont(global.iconFont or ui.GetFont(),size);
        if style.cog(ICON_FA_GEAR..'##craftSettings',accent) then
            require('utils/controlpanel').openPage('crafting');
        end
        ui.PopFont();
        ui.SameLine();
        if ui.SmallButton('X##craftClose') then model.close(); end
    end
    ui.Separator();
end

local function right(edge,label,color)
    ui.SameLine();
    ui.SetCursorPosX(math.max(ui.GetCursorPosX(),edge-ui.CalcTextSize(label)));
    ui.TextColored(color,label);
end

local function itemLabel(item,expense)
    if not expense then return item.count..' '..item.name; end
    local remaining=inventory.ready and number(inventory.totals[item.id] or 0) or '?';
    local quantity=item.count>1 and item.count..' ' or '';
    return quantity..item.name..' ('..remaining..')';
end

local function detail(item,expense,edge,c)
    local value=model.value(item);
    ui.BeginGroup();
    if expense then
        ui.TextColored(colors.gray,'-');
        ui.SameLine();
        if c.showIcons~=false then icon(item.id,ui.GetFontSize()); end
    end
    ui.TextColored(expense and colors.gray or colors.white,itemLabel(item,expense));
    right(edge,value and number(value)..'g' or '?',expense and colors.gray or colors.white);
    editor.endRow(item.name,item.id);
end

local function skillGains(row)
    for _,label in ipairs(row.gains or {}) do
        ui.TextColored(colors.green,label);
    end
end

local function current(c,row)
    local active=model.active;
    if active then
        local label=c.predict~=false and 'Predicting '..active.prediction..'...' or 'Crafting...';
        ui.TextColored(c.predict~=false and active.param==1 and colors.coral or accent,label);
        if c.showBar~=false then
            -- The server result ends the animation. The fill is an estimate.
            local progress=math.min(1,(model.now()-active.start)/17);
            ui.PushStyleColor(ImGuiCol_PlotHistogram,accent);
            ui.ProgressBar(progress,{-1,math.max(3,ui.GetFontSize()*0.3)},'');
            ui.PopStyleColor(1);
        end
    elseif not row then
        ui.TextColored(colors.gray,'Waiting for a craft');
    else
        local edge=ui.GetCursorPosX()+ui.GetContentRegionAvail();
        if c.showSkills~=false and #row.skills>0 then ui.TextWrapped(table.concat(row.skills,', ')); end
        if c.showSkills~=false then skillGains(row); end
        local net,missing=0,false;
        ui.BeginGroup();
        if row.output and c.showIcons~=false then icon(row.output.id,32); end
        ui.BeginGroup();
        if row.output then
            local value=model.value(row.output);
            net,missing=value or 0,value==nil;
            detail(row.output,false,edge,c);
        else ui.TextColored(colors.coral,'Break'); end
        for _,input in ipairs(row.inputs) do
            local value=model.value(input);
            net,missing=net-(value or 0),missing or value==nil;
            if c.showCosts~=false then detail(input,true,edge,c); end
        end
        local label=not row.output and 'Loss' or missing and 'Net' or net<0 and 'Loss' or 'Profit';
        ui.TextColored(colors.gray,'=');
        ui.SameLine();
        ui.TextColored(colors.white,label);
        right(edge,missing and '?' or number(math.abs(net))..'g',missing and colors.gray or results.profitColor(net));
        ui.EndGroup();
        ui.EndGroup();
        ui.Separator();
        local remaining=model.craftsRemaining(row,inventory);
        ui.TextColored(colors.white,'Crafts remaining');
        right(edge,remaining and number(remaining) or '?',remaining and colors.white or colors.gray);
    end
end

local function drawHistory(c,limit)
    local list=c.history;
    if #list==0 then ui.TextColored(colors.gray,'No crafting history yet'); return; end
    local first,last;
    page,last,first=style.historyPage(#list,page,accent);
    local lines=last-first+1;
    for i=first,last do
        local row=list[i];
        lines=lines+#(row.gains or {});
    end
    local scroll=lines>limit;
    if scroll then
        style.scrollbars(accent);
        ui.BeginChild('##craftHistory'..page,{0,ui.GetTextLineHeightWithSpacing()*limit},0);
    end
    local qtyWidth=ui.CalcTextSize('x999')+ui.GetStyle().ItemSpacing.x;
    for i=last,first,-1 do
        local row=list[i];
        local item=row.output;
        local edge=ui.GetCursorPosX()+ui.GetContentRegionAvail();
        if item then
            ui.BeginGroup();
            if c.showIcons~=false then icon(item.id,ui.GetFontSize()); end
            ui.TextColored(colors.white,item.name);
            right(edge-qtyWidth,row.outcome,row.outcome=='HQ' and accent or colors.gray);
            right(edge,'x'..item.count,colors.white);
            editor.endRow(item.name,item.id);
        else
            ui.TextColored(colors.coral,'Break');
        end
        if scroll and i==last and model.follow and c.autoScroll~=false then ui.SetScrollHereY(0); end
        skillGains(row);
    end
    if scroll then ui.EndChild(); ui.PopStyleColor(4); end
end

local function contentWidth(c,s,rows,limit,size,stats,labelWidth)
    local layout=ui.GetStyle();
    local width=style.gatheringContentWidth();
    local gap=layout.ItemSpacing.x;
    local extra=(c.showIcons~=false and size+gap or 0)+gap;
    for _,stat in ipairs(stats) do
        local value=math.max(ui.CalcTextSize(stat[2]),(ui.CalcTextSize(stat[4])));
        width=math.max(width,2*(labelWidth+value)+8*layout.CellPadding.x);
    end
    local row=model.lastResult();
    local inset=row and row.output and c.showIcons~=false and 32+gap or 0;
    local function measure(item,expense)
        local value=model.value(item);
        local prefix=expense and ui.CalcTextSize('-')+extra or 0;
        width=math.max(width,inset+prefix+ui.CalcTextSize(itemLabel(item,expense))+gap
            +ui.CalcTextSize(value and number(value)..'g' or '?'));
    end
    if row then
        if row.output then measure(row.output); end
        if c.showCosts~=false then for _,input in ipairs(row.inputs) do measure(input,true); end end
    end
    if c.showResults~=false then
        if history then
            local _,last,first=style.historyRange(#c.history,page);
            for i=last,first,-1 do
                local entry=c.history[i];
                if entry.output then
                    width=math.max(width,extra+ui.CalcTextSize(entry.output.name..'  Unknown  x999')+layout.ScrollbarSize);
                end
            end
        else
            for _,item in pairs(s.items) do
                results.add(rows,item.id,item.name,item.count,prices.get(item.name,'crafting'),number);
            end
            width=math.max(width,results.measure(rows,size)+(#rows>limit and layout.ScrollbarSize or 0));
        end
    end
    return math.ceil(width+2*layout.WindowPadding.x+4);
end

function view.draw()
    accent=style.accent('crafting');
    if not model.visible then return; end
    local c,s=global.session.crafting,model.session;
    local gross,cost,gph,missing=model.stats();
    local elapsed=math.floor(s.seconds);
    local timer=('%d:%02d:%02d'):format(math.floor(elapsed/3600),math.floor(elapsed/60)%60,elapsed%60);
    local stats={
        {'HQ',number(s.HQ),'Gross',number(gross)},
        {'NQ',number(s.NQ),'Cost',number(cost)},
        {'Breaks',number(s.Break),'Net',number(gross-cost),gilColor=results.profitColor(gross-cost)},
        {'Time',timer,'GPH',number(gph),running=model.running(),
            toggleTimer=model.toggleTimer,gilColor=results.profitColor(gph)},
    };
    local opacity=1-(c.windowTransparency or global.session.transparency)/100;
    local scale=c.windowScale or global.session.scale;
    style.pushFont(ui.GetFont(),(global.baseFontSize or ui.GetFontSize())*scale);
    local size=ui.GetFontSize();
    local labelWidth=math.max(style.timerWidth(),(ui.CalcTextSize('Breaks')));
    local rows={showIcons=c.showIcons,opacity=opacity};
    local limit=style.itemLimit(c,history);
    if model.follow and c.autoScroll~=false then page=nil; end
    local width=contentWidth(c,s,rows,limit,size,stats,labelWidth);
    ui.SetNextWindowBgAlpha(opacity);
    ui.SetNextWindowPos({80+14*size,80},ImGuiCond_FirstUseEver);
    ui.SetNextWindowSize({width,0},ImGuiCond_Always);
    if ui.Begin('Crafting###lootz_crafting',true,ImGuiWindowFlags_NoDecoration) then
        ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
        style.buttons(accent,true);
        ui.PushStyleColor(ImGuiCol_Text,accent);
        header(size,c);
        current(c,model.lastResult());
        results.summary('##craftSummary',accent,opacity,labelWidth,stats);
        if missing then ui.TextColored(colors.gray,'Totals exclude unpriced items'); end
        ui.Separator();
        local switch,clear,toggle=style.sessionControls(history,c.showResults~=false,accent,'Crafting');
        if switch then
            history,page=not history,nil;
            if c.showResults==false then c.showResults=true; global.save(); end
        end
        if clear then model.clear(); page=nil; end
        if toggle then c.showResults=c.showResults==false; global.save(); end
        ui.PopStyleColor(4);
        ui.PopStyleVar(1);
        if c.showResults~=false and not clear and not switch and not toggle then
            if history then drawHistory(c,limit);
            elseif #rows>0 then
                if model.follow and c.autoScroll~=false then rows.scrollTo=s.latest; end
                style.scrollbars(accent);
                results.draw(rows,'crafting',size,accent,s.latest,'##craftItems',limit);
                ui.PopStyleColor(4);
            else ui.TextColored(colors.gray,'No crafted items yet'); end
            model.follow=nil;
        end
        editor.popup('crafting',accent);
    end
    ui.End();
    ui.PopFont();
end

return view;

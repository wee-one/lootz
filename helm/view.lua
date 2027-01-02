local priceEditorPopup=require('utils/priceeditor');
local rateDisplay=require('utils/gph');
local ui=const.imgui;
local icon=require('utils/itemicons');
local tracker=require('helm/tracker');
local model=require('helm/model');
local inventory=require('core/inventory');
local colors=const.colors;
local view={};
local history;
local historyPage;
local zoneKey,editingZone,skillInput,fatigueInput;
function view.reset()
    fatigueInput=nil;
    zoneKey,editingZone,skillInput=nil,nil,nil;
    view.key='harvesting';
    history=false;
    historyPage={};
end
view.reset();

local function zoneName(id)
    return AshitaCore:GetResourceManager():GetString('zones.names',id) or ('Zone '..id);
end
local function num(n)
    if not n then return '--'; end
    if n<0 then return '-'..num(-n); end
    return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,',''));
end
local function right(text,color)
    ui.SameLine();
    local pad=ui.GetContentRegionAvail()-ui.CalcTextSize(text);
    ui.SetCursorPosX(ui.GetCursorPosX()+math.max(0,pad));
    ui.TextColored(color or colors.white,text);
end
local style=require('utils/windowstyle');
local panel=require('utils/controlpanel');
local results=require('utils/results');
local menuIcons={harvesting='Moko Grass',excavation='Bone Chip',logging='Yew Log',mining='Copper Ore'};
local function activityButton(label,accent)
    ui.PushStyleColor(ImGuiCol_Text,accent);
    local clicked=ui.SmallButton(label);
    ui.PopStyleColor(1);
    return clicked;
end

local function fatigueCell(zone,width,height,accent,opacity)
    local draw=ui.GetWindowDrawList();
    local x,y=ui.GetCursorScreenPos();
    local a,b={x,y},{x+width,y+height};
    local fraction=zone.cap>0 and zone.left/zone.cap or 0;
    draw:AddRectFilled(a,b,ui.GetColorU32(results.highlightTint(accent,opacity)),3);
    if fraction>0 then
        local fill={accent[1],accent[2],accent[3],0.32};
        draw:AddRectFilled(a,{x+width*fraction,y+height},ui.GetColorU32(fill),3);
    end
    results.outline(a,b,accent);

    local pad=ui.GetStyle().ItemSpacing.x;
    local size=ui.GetFontSize();
    local count=('%d / %d'):format(zone.left,zone.cap);
    local countWidth=ui.CalcTextSize(count);
    local tint=zone.left<=10 and colors.coral or colors.white;
    draw:AddText({x+width-pad-countWidth,y+(height-size)/2},ui.GetColorU32(tint),count);
    local room=width-3*pad-countWidth;
    local factor=room/math.max(1,ui.CalcTextSize(zone.name));
    if factor<1 then style.pushFont(ui.GetFont(),math.max(1,math.floor(size*factor))); end
    draw:AddText({x+pad,y+(height-ui.GetFontSize())/2},ui.GetColorU32(colors.white),zone.name);
    if factor<1 then ui.PopFont(); end
    ui.Dummy({width,height});
    if ui.IsItemHovered() then
        ui.BeginTooltip();
        ui.TextUnformatted(('%s  %d / %d remaining'):format(zone.name,zone.left,zone.cap));
        ui.EndTooltip();
    end
end

local function recoveryLabel(labels,room)
    if ui.CalcTextSize(labels.name)<=room then return labels.name; end
    if ui.CalcTextSize(labels.short)<=room then return labels.short; end
    return labels.initials;
end

local function recoveryCells(key,current)
    local zones={};
    for _,id in ipairs(model.zones(key,current)) do
        if id~=current and model.skillCap(key,id) then
            local used,capped,cap=model.fatigue(key,id);
            if used>0 then
                zones[#zones+1]={labels=model.zoneLabels[id],left=capped and 0 or math.max(0,cap-used),cap=cap};
            end
        end
    end
    if #zones==0 then return; end

    local available=ui.GetContentRegionAvail();
    local gap=math.min(ui.GetStyle().ItemSpacing.x,available/(4*#zones));
    local width=math.max(1,(available-gap*(#zones-1))/#zones);
    local room=math.max(1,width*0.6-gap);
    local size=math.floor(ui.GetFontSize()*0.9);
    local height=size+2;
    local draw=ui.GetWindowDrawList();
    local track=ui.GetColorU32({0.7,0.7,0.7,0.38});
    local fill=ui.GetColorU32({0.84,0.84,0.84,1});
    local thickness=math.max(2,math.floor(size*0.24));
    for i,zone in ipairs(zones) do
        if i>1 then ui.SameLine(0,gap); end
        local x,y=ui.GetCursorScreenPos();
        style.pushFont(ui.GetFont(),size);
        local label=recoveryLabel(zone.labels,room);
        local textWidth=ui.CalcTextSize(label);
        if textWidth>room then
            ui.PopFont();
            style.pushFont(ui.GetFont(),math.max(1,math.floor(size*room/textWidth)));
            textWidth=ui.CalcTextSize(label);
        end
        draw:AddText({x,y+(height-ui.GetFontSize())/2},fill,label);
        ui.PopFont();
        local start=x+math.min(room,textWidth)+gap;
        local top=y+math.floor((height-thickness)/2);
        local fraction=zone.cap>0 and zone.left/zone.cap or 0;
        draw:AddRectFilled({start,top},{x+width,top+thickness},track,1);
        if fraction>0 then
            draw:AddRectFilled({start,top},{start+(x+width-start)*fraction,top+thickness},fill,1);
        end
        ui.Dummy({width,height});
        if ui.IsItemHovered() then
            ui.BeginTooltip();
            ui.TextUnformatted(('%s  %d / %d remaining'):format(zone.labels.name,zone.left,zone.cap));
            ui.EndTooltip();
        end
    end
end

local function zoneTable(key,current,accent)
    if ui.BeginTable('##helm_zone_caps',3,ImGuiTableFlags_SizingStretchProp) then
        -- Keep both numbers readable and let zone names wrap in the space left.
        local fatigueWidth=2*ui.CalcTextSize('888')+2*ui.GetStyle().ItemSpacing.x+2*ui.GetFontSize();
        ui.TableSetupColumn('Zone',ImGuiTableColumnFlags_WidthStretch,1);
        ui.TableSetupColumn('Fatigue',ImGuiTableColumnFlags_WidthFixed,fatigueWidth);
        ui.TableSetupColumn('Skill cap',ImGuiTableColumnFlags_WidthFixed,ui.CalcTextSize('Skill cap')+2);
        ui.TableNextRow();
        for _,label in ipairs({'Zone','Fatigue','Skill cap'}) do
            ui.TableNextColumn();
            ui.TextColored(accent,label);
        end
        for _,id in ipairs(model.zones(key,current)) do
            local used,capped,cap=model.fatigue(key,id);
            ui.TableNextRow();
            ui.TableNextColumn();
            ui.PushTextWrapPos(0);
            ui.TextColored(id==current and accent or colors.white,zoneName(id));
            ui.PopTextWrapPos();
            ui.TableNextColumn();
            if not model.skillCap(key,id) then
                ui.TextUnformatted('--');
            else
                local left=capped and 0 or math.max(0,cap-used);
                style.progress(left,cap,accent,left<=10 and colors.coral or colors.white,ui.GetFontSize()*0.31);
            end
            ui.TableNextColumn();
            ui.TextUnformatted(tostring(model.skillCap(key,id) or '--'));
        end
        ui.EndTable();
    end
end

local lostTitle='Lost to full inventory';
local function sessionRows(rows,lost,s,size,key,accent)
    if #rows+#lost==0 then ui.TextColored(colors.gray,'No items this session'); return; end
    local limit=style.itemLimit(model.config);
    local scroll=#rows+#lost>limit;
    if scroll and model.config.autoScroll~=false then
        local target=s.lastLost and lost or rows;
        target.scrollTo=s.scrollTo;
    end
    s.scrollTo=nil;
    results.draw(rows,'helm_'..key,size,accent,not s.lastLost and s.lastItem or nil,
        'helm_items_'..key,limit,lost,lostTitle,s.lastLost and s.lastItem or nil);
end
local function historyRows(list,size,key,accent,s)
    if #list==0 then ui.TextColored(colors.gray,'No history yet'); return; end
    local follow=s.followHistory and model.config.autoScroll~=false;
    s.followHistory=nil;
    local last,first;
    historyPage[key],last,first=style.historyPage(#list,follow and 1 or historyPage[key],accent);
    local limit=style.itemLimit(model.config,true);
    local scroll=last-first+1>limit;
    if scroll then ui.BeginChild('helm_history_'..key..'_'..historyPage[key],{0,ui.GetTextLineHeightWithSpacing()*limit},0); end
    for i=last,first,-1 do
        local row=list[i];
        local tool=row.broken and tracker.activities[key];
        local item=row.fatigue and 'Reached zone fatigue'
            or row.tooLow and 'Too low'
            or tool and (tool.name..' broke')
            or row.level and ('Skill up to %.1f'):format(row.level) or model.name(row.item);
        local name=row.item and item;
        if row.lost then item=item..' (Bag full)'; end
        local zone=zoneName(row.zone);
        local gap=ui.GetStyle().ItemSpacing.x;
        local iconId=row.item or (tool and tool.tool);
        local iconWidth=iconId and model.config.showIcons~=false and size+gap or 0;
        local fits=ui.CalcTextSize(item)+ui.CalcTextSize(zone)+iconWidth+gap<=ui.GetContentRegionAvail();
        ui.BeginGroup();
        if iconWidth>0 then icon(iconId,size); end
        if not fits then ui.PushTextWrapPos(0); end
        if row.level then ui.TextColored(colors.green,item);
        elseif row.lost or row.fatigue or row.broken or row.tooLow then ui.TextColored(colors.coral,item);
        else ui.TextUnformatted(item); end
        if follow and scroll and i==#list and not ui.IsItemVisible() then ui.SetScrollHereY(0); end
        if fits then
            right(zone,colors.gray);
        else
            ui.TextColored(colors.gray,zone);
            ui.PopTextWrapPos();
        end
        priceEditorPopup.endRow(name,row.item);
    end
    if scroll then ui.EndChild(); end
end

local function appearance(c)
    local scale=c.windowScale or (c.scale~=1 and c.scale) or global.session.scale;
    local transparency=c.windowTransparency or (c.transparency~=15 and c.transparency) or global.session.transparency;
    return scale,transparency;
end

local stackSizes={};
local function formatTools(id,count)
    if not count then return num(count); end
    local size=stackSizes[id];
    if not size then
        local item=AshitaCore:GetResourceManager():GetItemById(id);
        size=item and item.StackSize;
        if not size or size<1 then return num(count); end
        stackSizes[id]=size;
    end
    return string.format('%d (%d + %d)',count,math.floor(count/size),count%size);
end

local function summary(key,info,s)
    local seconds,gross,cost,net,gph=model.stats(key);
    gph=rateDisplay.display(model.session[key],gph);
    local timer=('%d:%02d:%02d'):format(math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60);
    local stock=inventory.ready and (inventory.totals[info.tool] or 0);
    local rows={
        {info.name..'s',formatTools(info.tool,stock),'Gross',num(gross),valueColor=stock and stock<13 and colors.coral or colors.white},
        {'Broken',num(s.broken),'Cost',num(cost)},
        {'Finds',num(s.total),'Net',num(net),gilColor=results.profitColor(net)},
        {'Time',timer,'GPH',num(gph),running=model.timerRunning(key),
            toggleTimer=function() model.toggleTimer(key); end,gilColor=results.profitColor(gph)},
    };
    local label,value=style.timerWidth(),0;
    for _,row in ipairs(rows) do
        label=math.max(label,ui.CalcTextSize(row[1]),(ui.CalcTextSize(row[3])));
        value=math.max(value,ui.CalcTextSize(row[2]),(ui.CalcTextSize(row[4])));
    end
    return rows,label,2*(label+value)+8*ui.GetStyle().CellPadding.x;
end

function view.draw()
    local c,key=model.config,view.key;
    local info,s=tracker.activities[key],model.session[key];
    local full=inventory.freeSlots()==0;
    local scale,transparency=appearance(c);
    local font,size=ui.GetFont(),(global.baseFontSize or ui.GetFontSize())*scale;
    local showHistory=history;
    local accent=style.accent(key);
    local rows={showIcons=c.showIcons};
    local lost={showIcons=c.showIcons};
    local close=false;
    style.pushFont(font,size);
    local layout=ui.GetStyle();
    local stats,labelWidth,statsWidth=summary(key,info,s);
    local width=math.max(style.gatheringContentWidth(),statsWidth);
    if c.expanded and not showHistory and (s.total>0 or next(s.lost)) then
        for id,count in pairs(s.items) do
            results.add(rows,id,model.name(id),count,model.price(id),num);
        end
        for id,count in pairs(s.lost) do
            results.add(lost,id,model.name(id),count);
        end
        local scrollbar=#rows+#lost>style.itemLimit(c) and layout.ScrollbarSize or 0;
        local content=#rows>0 and results.measure(rows,size) or 0;
        if #lost>0 then content=math.max(content,results.measure(lost,size,true),ui.CalcTextSize(lostTitle)); end
        width=math.max(width,content+scrollbar);
    end
    ui.PopFont();
    ui.SetNextWindowSize({math.ceil(width+2*layout.WindowPadding.x+4),0},ImGuiCond_Always);
    local opacity=full and 0.9 or 1-transparency/100;
    ui.SetNextWindowBgAlpha(opacity);
    style.scrollbars(accent);
    if full then ui.PushStyleColor(ImGuiCol_WindowBg,{0.58,0.035,0.035,1}); end
    local visible=ui.Begin('HELM###helmWindow',true,ImGuiWindowFlags_NoDecoration);
    if full then ui.PopStyleColor(1); end
    if visible then
        style.pushFont(font,size);
        ui.PushStyleVar(ImGuiStyleVar_FrameBorderSize,0);
        style.buttons(accent,true);
        ui.PushStyleColor(ImGuiCol_ChildBg,{0,0,0,0});
        if c.showIcons~=false then icon(info.tool,size); end
        style.pushFont(font,style.headingSize(size));
        local clicked=activityButton(info.title..'##helm_select',accent);
        ui.PopFont();
        ui.SameLine(0,0);
        style.pushFont(global.iconFont or font,size);
        local arrow=activityButton((ICON_FA_CARET_DOWN or 'v')..'##helm_arrow',accent);
        ui.PopFont();
        if clicked or arrow then ui.OpenPopup('helm_activity'); end
        if ui.BeginPopup('helm_activity') then
            for _,k in ipairs(tracker.order) do
                local color=style.accent(k);
                ui.PushStyleColor(ImGuiCol_Text,color);
                style.selection(color);
                if c.showIcons~=false then icon(menuIcons[k],size); end
                if ui.Selectable(tracker.activities[k].title,k==key) then view.key=k; end
                ui.PopStyleColor(4);
            end
            ui.EndPopup();
        end
        local layout=ui.GetStyle();
        local closeX=ui.GetWindowWidth()-layout.WindowPadding.x-ui.CalcTextSize('X')-2*layout.FramePadding.x;
        local gear=ICON_FA_GEAR or 'Settings';
        style.pushFont(global.iconFont or font,size);
        ui.SameLine();
        local gearX=closeX-layout.ItemSpacing.x-ui.CalcTextSize(gear)-2*layout.FramePadding.x;
        ui.SetCursorPosX(gearX);
        local hovered=style.headerControls(ui.GetWindowWidth()-layout.WindowPadding.x-gearX);
        if hovered and style.cog(gear..'##helm_settings',accent) then panel.openPage('helm'); end
        ui.PopFont();
        if hovered then
            ui.SameLine();
            ui.SetCursorPosX(closeX);
            close=activityButton('X##helm_close',accent);
        end
        if full then ui.TextUnformatted('[Bag full]'); end
        if c.horizon then
            local zone=AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0);
            local used,capped,cap=model.fatigue(key,zone);
            local name=zoneName(zone);
            local skillCap=model.skillCap(key,zone);
            ui.TextUnformatted(('Skill %.1f'):format(c.levels[key]));
            right('Cap '..(skillCap or '--'));
            if not skillCap then
                ui.TextColored(accent,name);
                ui.TextWrapped(info.title..' not supported in this zone. Add it in HELM settings > Zone.');
            else
                local current={name=name,left=capped and 0 or math.max(0,cap-used),cap=cap};
                fatigueCell(current,ui.GetContentRegionAvail(),24*scale,accent,opacity);
                if capped then
                    ui.TextColored(colors.coral,'Fatigued');
                    right('Gather in another zone',colors.gray);
                end
                recoveryCells(key,zone);
            end
            if activityButton((c.showZones and 'Hide' or 'Show')..' global fatigue###helm_zone_fatigue',accent) then
                c.showZones=not c.showZones;
                model.save();
            end
            if c.showZones then zoneTable(key,zone,accent); end
        end
        ui.Separator();
        results.summary('##helmSummary',accent,opacity,labelWidth,stats);
        ui.Separator();
        local switch,clear,toggle=style.sessionControls(history,c.expanded,accent,info.title);
        if switch then
            history=not history;
            historyPage[key]=nil;
            if not c.expanded then c.expanded=true; model.save(); end
        end
        if clear then
            model.clearSession(key);
            rows,lost={},{}; s=model.session[key];
        end
        if toggle then
            c.expanded=not c.expanded;
            model.save();
        end
        if c.expanded then
            if showHistory then historyRows(c.history[key],size,key,accent,s); else sessionRows(rows,lost,s,size,key,accent); end
        end
        priceEditorPopup.popup('helm',accent);
        ui.PopStyleColor(4);
        ui.PopStyleVar(1);
        ui.PopFont();
    end
    ui.End();
    ui.PopStyleColor(4);
    return close;
end

local function generalSettings(c,accent,windowButton)
    if not style.beginGeneral('helm',accent) then return; end
    if windowButton then windowButton(); end
    local pin={c.mode=='show'};
    if style.switch('Keep visible',pin,accent) then c.mode=pin[1] and 'show' or 'auto'; model.save(); end
    style.hobbyResults(c,'HELM',accent,model.save,appearance(c));
    style.heading(accent,'Session retention');
    require('utils/retention').draw(c,function() model.setRetention(c.retention,c.retentionHours); end);
    ui.Separator();
    style.heading(accent,'Activity settings');
    local horizon={c.horizon};
    if style.switch('Horizon mode',horizon,accent) then
        c.horizon=horizon[1]; model.save();
    end
    ui.Separator();
    style.heading(accent,'Tool prices');
    ui.TextWrapped('Enter gil per tool. Mining and Excavation share the pickaxe price. Only broken tools count toward cost.');
    for _,key in ipairs({'harvesting','mining','logging'}) do
        local info=tracker.activities[key];
        local value={c.toolPrices[info.tool]};
        ui.TextUnformatted(info.name);
        ui.SetNextItemWidth(8*ui.GetFontSize());
        if ui.InputInt('##'..info.name,value,0,0) then
            c.toolPrices[info.tool]=math.max(0,value[1]);
        end
        if ui.IsItemDeactivatedAfterEdit() then model.save(); end
    end
    if c.horizon then
        ui.Separator();
        style.heading(accent,'Activity levels');
        if ui.BeginTable('##helm_levels',2,ImGuiTableFlags_SizingStretchSame) then
            for _,k in ipairs(tracker.order) do
                ui.TableNextColumn();
                ui.TextColored(style.accent(k),tracker.activities[k].title);
                local level={c.levels[k]};
                ui.SetNextItemWidth(-1);
                if ui.InputFloat('##level_'..k,level,0,0,'%.1f') then
                    c.levels[k]=math.max(0,math.floor(level[1]*10+0.5)/10);
                end
                if ui.IsItemDeactivatedAfterEdit() then model.save(); end
            end
            ui.EndTable();
        end
    end
    ui.EndTable();
end

local function zoneEditor(c)
    local zone=AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0);
    if not zone or zone<=0 then ui.TextUnformatted('Waiting for the current zone.'); return; end
    if editingZone~=zone then
        editingZone,zoneKey,skillInput,fatigueInput=zone,view.key,nil,nil;
    end
    style.heading(style.accent(zoneKey),zoneName(zone));
    ui.TextWrapped('Set the activity skill cap and correct current fatigue here. Change your own skill in General.');
    ui.TextUnformatted('Activity');
    ui.SetNextItemWidth(12*ui.GetFontSize());
    if ui.BeginCombo('##zone_activity',tracker.activities[zoneKey].title) then
        for _,key in ipairs(tracker.order) do
            if ui.Selectable(tracker.activities[key].title,zoneKey==key) and key~=zoneKey then zoneKey,skillInput,fatigueInput=key,nil,nil; end
        end
        ui.EndCombo();
    end
    local cap=model.skillCap(zoneKey,zone);
    local custom=c.skillCaps[zoneKey][zone];
    ui.TextUnformatted('Skill cap');
    skillInput=skillInput or {cap or 0};
    ui.SetNextItemWidth(9*ui.GetFontSize());
    ui.InputInt('##zone_skill_cap',skillInput,1,10);
    local used=fatigueInput or {(model.fatigue(zoneKey,zone))};
    ui.TextUnformatted(('Current fatigue (cap %d)'):format(model.cap(zoneKey,zone)));
    ui.SetNextItemWidth(9*ui.GetFontSize());
    if ui.InputInt('##zone_used',used,1,10) then fatigueInput=used; end
    if ui.Button('Save changes') and skillInput[1]>0 then
        local corrected=fatigueInput and math.max(0,fatigueInput[1]);
        if skillInput[1]~=cap then
            model.setSkillCap(zoneKey,zone,skillInput[1],corrected);
        elseif corrected then
            model.setFatigue(zoneKey,zone,corrected);
        end
        skillInput,fatigueInput=nil,nil;
    end
    if custom and ui.Button(model.builtIn(zoneKey,zone) and 'Restore built-in cap' or 'Remove custom zone') then
        model.setSkillCap(zoneKey,zone,nil);
        skillInput,fatigueInput=nil,nil;
    end
end

function view.drawSettings(windowButton)
    local c=model.config;
    local accent=style.accent(view.key);
    style.pushTabs(accent);
    if ui.BeginTabBar('##helm_settings_tabs',ImGuiTabBarFlags_DrawSelectedOverline) then
        if ui.BeginTabItem('General') then
            generalSettings(c,accent,windowButton);
            ui.EndTabItem();
        end
        if ui.BeginTabItem('Prices') then require('utils/priceeditor').draw(accent,'helm'); ui.EndTabItem(); end
        if ui.BeginTabItem('Zone') then zoneEditor(c); ui.EndTabItem(); end
        if ui.BeginTabItem('Theme') then
            if ui.BeginTable('##helm_themes',2,ImGuiTableFlags_SizingStretchSame) then
                for _,key in ipairs(tracker.order) do
                    ui.TableNextColumn();
                    style.themePicker(key,tracker.activities[key].title);
                end
                ui.EndTable();
            end
            ui.EndTabItem();
        end
        ui.EndTabBar();
    end
    ui.PopStyleColor(7);
end

return view;

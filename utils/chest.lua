-- Message numbers belong to the zone. Pair an unlock line with one local
-- unparameterized result before trusting that number on later chest trades.
local chest = {deadline=0, approximate=true};
local trade, illusionUntil, rewardUntil;

function chest.reset()
    chest.deadline, chest.approximate = 0, true;
    trade, illusionUntil, rewardUntil = nil, nil, nil;
end
local function clock() return ashita.time.clock().ms; end

local function start(ms)
    chest.deadline, chest.approximate = ms + 1800000, true;
end

function chest.packetOut(e)
    if e.id~=0x036 or e.blocked or math.min(e.size or #e.data,#e.data)<61 then return; end
    trade,rewardUntil=nil,nil;
    local data=e.data;
    local target=struct.unpack('I',data,5);
    local index=struct.unpack('H',data,59);
    if target==0 or index>=0x900 or data:byte(61)~=1 then return; end
    local memory=AshitaCore:GetMemoryManager();
    local entities=memory:GetEntity();
    if not entities or entities:GetServerId(index)~=target then return; end
    local name=(entities:GetName(index) or ''):gsub('%z.*',''):gsub('_',' '):lower():match('^%s*(.-)%s*$');
    local coffer=name=='treasure coffer';
    if not coffer and name~='treasure chest' then return; end
    local party=memory:GetParty();
    local zone,player=party:GetMemberZone(0),party:GetMemberServerId(0);
    -- Gil awards use the same local message independently of zone timer IDs.
    rewardUntil=clock()+8000;
    if coffer and zone~=153 then return; end
    if zone and zone>0 and player and player>0 then
        trade={zone=zone,player=player,target=target,coffer=coffer,untilMs=clock()+8000};
    end
end

function chest.packetIn(e)
    if e.injected then return; end
    if e.id==0x00A or e.id==0x00B then trade,illusionUntil,rewardUntil=nil,nil,nil; return; end
    if e.id==0x053 and rewardUntil and clock()<=rewardUntil then
        local data=e.data;
        if math.min(e.size or #data,#data)<16 or struct.unpack('H',data,13)~=19 then return; end
        local amount=struct.unpack('I',data,5);
        if amount>0 then
            rewardUntil=nil;
            return amount;
        end
    end
    if not trade or (e.id~=0x02A and e.id~=0x036) then return; end
    local ms=clock();
    if ms>trade.untilMs then trade=nil; return; end
    local data=e.data;
    local special=e.id==0x02A;
    if math.min(e.size or #data,#data)<(special and 28 or 13) then return; end
    local sender=struct.unpack('I',data,5);
    if sender~=trade.player and sender~=trade.target then return; end
    if special and data:sub(9,24)~=string.rep(string.char(0),16) then return; end
    local message=struct.unpack('H',data,special and 27 or 11);
    -- The Boyahda Tree coffer uses chest wording in chat. Keep its observed
    -- result IDs separate from the learned Treasure Chest signatures.
    if trade.coffer then
        if not special or sender~=trade.player or trade.started then return; end
        if message==39944 then
            start(ms);
            trade.started=true;
        elseif message==39950 then
            illusionUntil=ms+8000;
            trade=nil;
        end
        return;
    end
    local signature=('%d/%s/%d'):format(e.id,sender==trade.player and 'player' or 'chest',message);
    if global.session.chestUnlocks[trade.zone]==signature then
        if not trade.started then start(ms); trade.started=true; end
    elseif not e.blocked then
        if trade.signature and trade.signature~=signature then trade.ambiguous=true; end
        trade.signature,trade.ms=signature,ms;
    end
end

-- The delayed discern line may arrive in a different mode from the illusion.
-- Return only a duration, never the sender or surrounding chat.
function chest.discern(text)
    local line=text:gsub('[\030\031].',''):gsub('%c',''):lower();
    local value=line:match('you discern the illusion will remain for (.*)');
    if not value then return; end
    return value:match('^(%d+ minutes? and %d+ seconds?)') or value:match('^(%d+ minutes?)')
        or value:match('^(%d+ seconds?)') or value:match('^(%d+:%d%d)');
end

function chest.textIn(e)
    local mode=e.mode and e.mode%256;
    local filtered=e.filtered or e.injected or (mode and (mode<=15 or mode==26 or mode==27));
    local line=e.message:gsub('[\030\031].',''):lower();
    if filtered then
        if not illusionUntil or clock()>illusionUntil then return; end
        local duration=chest.discern(e.message);
        if not duration then return; end
        line='illusion will remain for '..duration;
    end
    if line:find('was but an illusion',1,true) then
        illusionUntil=clock()+8000;
        trade=nil;
    end
    if line:find('you unlock the chest',1,true) then
        local ms=clock();
        if trade and ms<=trade.untilMs and trade.started then trade=nil; return; end
        if trade and ms<=trade.untilMs and trade.ms and ms-trade.ms<=500 and not trade.ambiguous then
            global.session.chestUnlocks[trade.zone]=trade.signature;
            global.save();
            ms=trade.ms;
        end
        trade=nil;
        start(ms);
        return;
    end
    local duration=line:match('illusion will remain(.*)');
    if not duration or line:find('coffer',1,true) then return; end
    trade=nil;
    local minutes,seconds=duration:match('(%d+):(%d%d)');
    minutes=tonumber(minutes or duration:match('(%d+)%s*min'));
    seconds=tonumber(seconds or duration:match('(%d+)%s*sec'));
    if not minutes and not seconds then return; end
    local ms=clock();
    local remaining=((minutes or 0)*60+(seconds or 0))*1000;
    if not seconds then
        -- Preserve a running timer inside the reported minute. Otherwise add
        -- a visibility buffer for the unreported seconds, including "0 minutes".
        local left=chest.deadline-ms;
        if left>0 and left>=remaining and left<remaining+60000 then return; end
        remaining=remaining+45000;
    end
    chest.deadline, chest.approximate=ms+remaining,seconds==nil;
end

return chest;

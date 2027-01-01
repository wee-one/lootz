-- A gain (38) reports tenths, while a level-up (53) confirms the whole level.
-- Keep the pair on its cast or synthesis so a later action gets its own entry.
return function(level,basic,previous)
    local paired=previous and previous.message~=basic.message;
    local gain=paired and previous or {message=basic.message,base=level};
    if basic.message==38 then gain.tenths=basic.value;
    else gain.whole=basic.value; end
    if gain.tenths and gain.base then
        level=(math.floor(gain.base*10+0.5)+gain.tenths)/10;
    end
    if gain.whole and (not level or math.floor(level)~=gain.whole) then
        level=gain.whole;
    end
    if level then gain.label=('Skill up to %.1f'):format(level); end
    return level,gain,paired;
end

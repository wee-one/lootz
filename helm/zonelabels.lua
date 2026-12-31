-- Generate labels for the whole supported set so a zone keeps its abbreviation
-- when other zones finish recovering or the player switches activities.
local function abbreviate(words,lengths,short)
    local parts={};
    for i,word in ipairs(words) do
        local prefix=word:sub(1,lengths[i]);
        if short then
            if i==#words then prefix=word;
            elseif #prefix<#word then prefix=prefix..'.'; end
        end
        parts[i]=prefix;
    end
    return table.concat(parts,short and ' ' or '');
end

-- A longer prefix can collide with another group's initials, so recheck the
-- whole set after each pass. Expand a group together to avoid order dependence.
local function resolve(zones,field)
    local changed;
    repeat
        changed=false;
        local groups={};
        for _,zone in pairs(zones) do
            local label=abbreviate(zone.words,zone.lengths,field=='short');
            zone[field]=label..(zone.suffix or '');
            local key=zone[field]:lower();
            groups[key]=groups[key] or {};
            table.insert(groups[key],zone);
        end
        for _,group in pairs(groups) do
            if #group>1 then
                local first=group[1];
                local expand;
                for i,word in ipairs(first.words) do
                    for _,zone in ipairs(group) do
                        local alt=zone.words[i];
                        if alt and alt:lower()~=word:lower() and
                                (first.lengths[i]<#word or zone.lengths[i]<#alt) then
                            expand=i;
                            break;
                        end
                    end
                    if expand then break; end
                end
                for _,zone in ipairs(group) do
                    if expand and zone.words[expand] then
                        zone.lengths[expand]=math.min(#zone.words[expand],zone.lengths[expand]+1);
                    else
                        zone.suffix='-'..zone.id;
                    end
                end
                changed=true;
            end
        end
    until not changed;
end

return function(defaults,custom)
    local resources=AshitaCore:GetResourceManager();
    local zones={};
    for _,source in ipairs({defaults,custom}) do
        for _,caps in pairs(source) do
            for id in pairs(caps) do
                if not zones[id] then
                    local name=resources:GetString('zones.names',id) or ('Zone '..id);
                    local zone={id=id,name=name,words={},lengths={}};
                    for word in name:gmatch('%S+') do
                        zone.words[#zone.words+1]=word;
                        zone.lengths[#zone.lengths+1]=1;
                    end
                    zones[id]=zone;
                end
            end
        end
    end
    resolve(zones,'short');
    resolve(zones,'initials');
    for _,zone in pairs(zones) do zone.words,zone.lengths,zone.suffix=nil,nil,nil; end
    return zones;
end

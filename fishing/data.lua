local prices = require('utils/itemprices');
local data = {};

local function addCatch(log,row)
    if not row.name or not row.count or row.count<=0 then return; end
    local key=table.concat({row.zone or 0,row.rodId or 0,row.baitId or 0,row.id or row.name:lower()},':');
    local entry=log[key];
    if not entry then
        entry=T{zone=row.zone,rodId=row.rodId,baitId=row.baitId,name=row.name,count=0};
        log[key]=entry;
    end
    entry.count=entry.count+row.count;
end

function data.config()
    local c = global.session;
    c.fishing = c.fishing or T{};
    local f = c.fishing;
    f.catalog = f.catalog or T{};
    f.history = f.history or T{};
    -- Seed once from retained catches. Catalog totals cannot identify the gear used.
    if not f.catchLog then
        f.catchLog=T{};
        for _,row in ipairs(f.history) do addCatch(f.catchLog,row); end
    end
    return f;
end

function data.record(name, count, outcome, hq, id, cast)
    local c = data.config();
    if name then
        prices.observe(name, 'fishing');
        local key = name:lower();
        local entry = c.catalog[key] or T{name=name, count=0};
        entry.id,entry.name = id,name;
        entry.count = entry.count + count;
        c.catalog[key] = entry;
    end
    local list = c.history;
    while #list >= 1000 do table.remove(list, 1); end
    list[#list+1] = T{id=id, name=name, count=count, outcome=outcome, hq=hq,
        rodId=cast and cast.rodId, baitId=cast and cast.baitId,
        zone=cast and cast.zone or AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0)};
    if name then addCatch(c.catchLog,list[#list]); end
    global.save();
end

return data;

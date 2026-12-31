-- Keep the original and beta windows on the same Vana'diel date and ore rules.
local model = {};
local days = {'Firesday','Earthsday','Watersday','Windsday','Iceday','Lightningday','Lightsday','Darksday'};
local elements = {'Fire','Earth','Water','Wind','Ice','Lightning','Light','Dark'};
local function pointer(signature, offset)
    local p = ashita.memory.find('FFXiMain.dll',0,signature,0,0);
    return p and p ~= 0 and ashita.memory.read_uint32(p+offset) or 0;
end
local timePtr = pointer('B0015EC390518B4C24088D4424005068',0x34);
local weatherPtr = pointer('66A1????????663D????72',2);

function model.conditions(level,day,weather)
    local w = {level=level,weather=const.weather[weather] or 'Unknown',
        skillOK=level>=60,weatherOK=const.weather[weather] ~= nil and weather > 2};
    if day then
        local i = day%8+1;
        w.day, w.ore = days[i], elements[i] .. ' Ore';
        local moon = const.moon[(day+26)%84+1];
        w.moon = moon.percent .. '% ' .. (moon.phase:match('^%S+') or '');
        w.moonOK = moon.phase == 'Waxing Crescent' and moon.percent > 6 and moon.percent < 25;
        w.eligible = w.skillOK and w.weatherOK and w.moonOK;
        local rank = math.floor(level/10);
        w.calculated = math.floor(0.85*(0.5+rank/20)*math.max(moon.percent,100-moon.percent));
    end
    return w;
end

function model.read(level)
    local day = timePtr ~= 0 and math.floor((ashita.memory.read_uint32(timePtr+12)+92514960)/3456) or nil;
    local weather = weatherPtr ~= 0 and ashita.memory.read_uint8(weatherPtr) or nil;
    return model.conditions(level,day,weather);
end

return model;

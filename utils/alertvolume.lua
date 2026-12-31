-- Scale only Lootz's signed 16-bit PCM samples. Ashita plays the resulting
-- file normally, without changing the volume of the shared audio session.
local ffi = require('ffi');
local cache = {};

local function uint(data, at)
    local a,b,c,d = data:byte(at,at+3);
    return a + b*256 + c*65536 + d*16777216;
end

local function samples(wav)
    if wav:sub(1,4) ~= 'RIFF' or wav:sub(9,12) ~= 'WAVE' then return; end
    local at, pcm = 13, false;
    while at+7 <= #wav do
        local chunk, size = wav:sub(at,at+3), uint(wav,at+4);
        at = at+8;
        if at+size-1 > #wav then return; end
        if chunk == 'fmt ' and size >= 16 then
            pcm = wav:sub(at,at+1) == '\1\0' and wav:sub(at+14,at+15) == '\16\0';
        elseif chunk == 'data' and pcm and size > 0 and size%2 == 0 then
            return at, size;
        end
        at = at+size+size%2;
    end
end

return function(source, sound, volume)
    local dir = global.manageSettings.settings_path();
    local last = cache[sound];
    if last and last.dir == dir and last.volume == volume then return last.path; end
    local input = io.open(source,'rb');
    if not input then return; end
    local wav = input:read('*a');
    input:close();
    local at, size = samples(wav);
    if not at then return; end
    local buffer = ffi.new('int16_t[?]',size/2);
    ffi.copy(buffer,wav:sub(at,at+size-1),size);
    local gain = volume/100;
    for i=0,size/2-1 do buffer[i] = buffer[i]*gain; end

    -- Alternate files so a preview can finish while a new level is prepared.
    local slot = last and 1-last.slot or 0;
    ashita.fs.create_dir(dir);
    local path = dir..'alert_'..sound..slot..'.wav';
    local output = io.open(path,'wb');
    if not output then return; end
    local written = output:write(wav:sub(1,at-1),ffi.string(buffer,size),wav:sub(at+size));
    if not output:close() or not written then return; end
    cache[sound] = {dir=dir,volume=volume,path=path,slot=slot};
    return path;
end

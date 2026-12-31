-- Share one managed texture per resolved resource across windows. The host releases
-- cached COM objects through gc_safe_release when the Lua state is unloaded.
local textures = {};
local ok, d3d = pcall(require,'d3d8');
local ffi = ok and require('ffi');

local function load(key)
    local resources = AshitaCore:GetResourceManager();
    local item;
    if type(key)=='number' then item = resources:GetItemById(key);
    else item = resources:GetItemByName(key,0) or resources:GetItemByName(key,1); end
    if not item or not item.Bitmap or not item.ImageSize or item.ImageSize<=0 then return; end
    local device = d3d.get_device();
    if device==nil then return; end
    local ptr = ffi.new('IDirect3DTexture8*[1]');
    local c = ffi.C;
    local result = c.D3DXCreateTextureFromFileInMemoryEx(device,item.Bitmap,item.ImageSize,
        0xFFFFFFFF,0xFFFFFFFF,1,0,c.D3DFMT_A8R8G8B8,c.D3DPOOL_MANAGED,
        c.D3DX_DEFAULT,c.D3DX_DEFAULT,0xFF000000,nil,nil,ptr);
    if result~=0 or ptr[0]==nil then return; end
    return d3d.gc_safe_release(ffi.cast('IDirect3DTexture8*',ptr[0]));
end

return function(key,size)
    if not ok or not key then return; end
    if textures[key]==nil then
        local found, texture = pcall(load,key);
        textures[key] = found and texture or false;
    end
    if textures[key] then
        const.imgui.Image(tonumber(ffi.cast('uint32_t',textures[key])),{size,size});
        const.imgui.SameLine();
    end
end

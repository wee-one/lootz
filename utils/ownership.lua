-- Read all bags separately from the inventory deltas used by gathering.
local inventory=require('core/inventory');
local slips=require('utils/slipitems');
local bags={'Inventory','Mog Safe','Storage','Temporary','Mog Locker','Mog Satchel',
    'Mog Sack','Mog Case','Wardrobe','Mog Safe 2','Wardrobe 2','Wardrobe 3',
    'Wardrobe 4','Wardrobe 5','Wardrobe 6','Wardrobe 7','Wardrobe 8'};
local ownership={};
local cache,revision,owner;
local function add(data,id,count)
    local entry=data[id] or {count=0};
    if count then entry.count=entry.count+count; else entry.slip=true; end
    data[id]=entry;
end

function ownership.read()
    if not inventory.ready then return; end
    local memory=AshitaCore:GetMemoryManager();
    local player=memory:GetParty():GetMemberServerId(0);
    if not player or player==0 then return; end
    if owner==player and revision==inventory.revision then return cache; end
    local inv=memory:GetInventory();
    if not inv then return; end
    local data={};
    for i=1,#bags do
        for slot=1,inv:GetContainerCountMax(i-1) or 0 do
            local item=inv:GetContainerItem(i-1,slot);
            if item and item.Id>0 and item.Id<65535 and item.Count>0 then
                add(data,item.Id,item.Count);
                local mapping=slips[item.Id];
                if mapping and item.Extra then
                    for pos,id in ipairs(mapping) do
                        local byte=item.Extra:byte(math.floor((pos-1)/8)+1) or 0;
                        local mask=2^((pos-1)%8);
                        if id>0 and byte%(2*mask)>=mask then add(data,id); end
                    end
                end
            end
        end
    end
    cache,revision,owner=data,inventory.revision,player;
    return data;
end
return ownership;

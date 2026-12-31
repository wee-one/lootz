-- Main inventory only. Slot zero contains gil.
local inbound = require('utils/packets').inbound;
local inventory = { slots = {}, totals = {}, ready = false, revision = 0 };
local maxSlot = 0;
local usedSlots = 0;
local zoning = false;
local syncAt = 0;

local parsers = {
    [0x01E] = { minSize = 10, parse = inbound.inventoryModify.parse },
    [0x01F] = { minSize = 13, parse = inbound.inventoryAssign.parse },
    [0x020] = { minSize = 16, parse = inbound.inventoryItem.parse },
};

local function add(counts, id, delta)
    local count = (counts[id] or 0) + delta;
    counts[id] = count ~= 0 and count or nil;
end

-- Apply a slot replacement as one operation, including removal of the
-- previous stack. Repeated absolute updates produce no additional change.
local function replace(slot, id, count, changes)
    local old = inventory.slots[slot];
    if old then
        if old.id == id and old.count == count then return; end
        add(inventory.totals, old.id, -old.count);
        add(changes, old.id, -old.count);
        inventory.slots[slot] = nil;
        usedSlots = usedSlots - 1;
    end
    if id and id > 0 and count > 0 then
        inventory.slots[slot] = { id = id, count = count };
        usedSlots = usedSlots + 1;
        add(inventory.totals, id, count);
        add(changes, id, count);
    end
end

function inventory.freeSlots()
    if inventory.ready then return maxSlot - usedSlots; end
end

-- Read live memory outside packet callbacks so Ashita has applied the update.
function inventory.resync()
    if zoning then return; end
    local inv = AshitaCore:GetMemoryManager():GetInventory();
    local size = inv and inv:GetContainerCountMax(0) or 0;
    if size < 1 then
        syncAt = os.clock() + 1;
        return;
    end
    inventory.revision=inventory.revision+1;
    local changes = {};
    for slot = 1, math.max(size, maxSlot) do
        local item = slot <= size and inv:GetContainerItem(0, slot);
        replace(slot, item and item.Id, item and item.Count or 0, changes);
    end
    maxSlot = size;
    syncAt = nil;
    local wasReady = inventory.ready;
    inventory.ready = true;
    if wasReady then return changes; end
end

function inventory.update()
    if syncAt and os.clock() >= syncAt then return inventory.resync(); end
end

function inventory.packetIn(e)
    if e.id == 0x00A or e.id == 0x00B then
        inventory.slots, inventory.totals = {}, {};
        maxSlot, usedSlots = 0, 0;
        inventory.ready, zoning, syncAt = false, true, nil;
        return;
    end
    if e.id == inbound.inventorySize.id and inventory.ready then
        syncAt = 0;
        return;
    end
    if e.id == 0x01D and e.data:byte(5) == 1 then
        zoning, syncAt = false, 0;
        return;
    end
    local parser = parsers[e.id];
    if not parser or not inventory.ready or e.blocked then return; end
    -- Include other bags and Extra-only changes (storage slip deposits).
    inventory.revision=inventory.revision+1;
    if #e.data < parser.minSize then
        syncAt = 0;
        return;
    end
    local update = parser.parse(e.data);
    local slot = update.slot;
    if update.container ~= 0 or slot == 0 then return; end
    local old = inventory.slots[slot];
    local id = update.item or (old and old.id);
    if slot < 1 or slot > maxSlot or update.quantity < 0
        or (update.quantity > 0 and (not id or id <= 0)) then
        -- A quantity-only packet for an unknown stack needs a fresh baseline.
        syncAt = 0;
        return;
    end
    local changes = {};
    replace(slot, id, update.quantity, changes);
    if next(changes) then return changes; end
end

return inventory;

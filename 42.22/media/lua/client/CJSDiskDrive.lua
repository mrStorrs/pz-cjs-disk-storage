require "CJSDiskLedger"
local L = CJSDiskLedger
local D = {}
CJSDiskDrive = D
D.type = "CJSDigital.Drive"
local tiers = {128,256,512,1024,4096,16384,65536}
D.capacity = {}
for _, tier in ipairs(tiers) do D.capacity["CJSDigital.Disk"..tier] = tier end

local function records()
    return ModData.getOrCreate("cjsDiskStorage.v1")
end

function D.slots(drive)
    local data = drive:getModData()
    if not data.diskSlots then data.diskSlots = {} end
    return data.diskSlots
end

function D.disk(id)
    return records()[id]
end

function D.near(player, drive)
    local world = drive:getWorldItem()
    if not world or world:getObjectIndex() < 0 then return false end
    local sq = world:getSquare()
    return sq and player:getZ() == sq:getZ() and player:getSquare():DistToProper(sq) <= 2
end

function D.insert(player, drive, item)
    local slots = D.slots(drive)
    local capacity = D.capacity[item:getFullType()]
    if not capacity or item:getOutermostContainer() ~= player:getInventory() then return "Disk is outside your inventory." end
    if #slots >= 8 then return "All eight slots are occupied." end
    if player:isEquipped(item) or player:isAttachedItem(item) then return "Unequip this disk first." end
    local ok,shell = pcall(cjsDiskEncode,item,false)
    if not ok or not shell then return "Could not preserve the disk casing." end
    local all = records()
    local id = item:getModData().diskKey
    if id and not all[id] then return "Disk record is unavailable." end
    if id and all[id].shell then return "Disk is already mounted." end
    if not id then
        all.sequence = (all.sequence or 0) + 1
        id = "disk"..all.sequence
        all[id] = L.create(capacity * 1000000)
    end
    all[id].shell = shell
    all[id].placed=true
    if D.onlineChanged then D.onlineChanged(all[id],true) end
    table.insert(slots, id)
    item:getContainer():Remove(item)
    L.revision=L.revision+1
    drive:getWorldItem():flagForHotSave()
end

function D.eject(player, drive, index)
    local slots = D.slots(drive)
    local disk = D.disk(slots[index])
    if not disk then return "Disk record is unavailable." end
    local ok,item = pcall(cjsDiskDecode,disk.shell)
    if not ok or not item then return "Could not restore the disk casing." end
    local id = slots[index]
    local empty = disk.size == 0
    item:getModData().diskKey = not empty and id or nil
    if not player:getInventory():AddItem(item) then return "Could not eject disk." end
    table.remove(slots, index)
    disk.shell = nil
    disk.placed=nil
    if D.onlineChanged then D.onlineChanged(disk,false) end
    if empty then records()[id] = nil end
    L.revision=L.revision+1
    drive:getWorldItem():flagForHotSave()
end

local hiddenTypes={}
function D.hidden(kind)
    if hiddenTypes[kind]==nil then
        local script=getScriptManager():FindItem(kind)
        hiddenTypes[kind]=(kind=="Base.CarKey" or kind:match("^Base%.KeyRing") or kind:match("^TransmogDE%.")) or
            (script and (script:getItemType()==ItemType.KEY or script:getItemType()==ItemType.KEY_RING or script:hasTag(ItemTag.KEY_RING))) or false
    end
    return hiddenTypes[kind]
end

function D.hiddenCarried(player,item)
    local kind=item:getFullType()
    return item:isFavorite() or player:getWornItems():contains(item) or player:isAttachedItem(item)
        or D.hidden(kind) or (SaucedCarts and SaucedCarts.isRegistered and SaucedCarts.isRegistered(kind))
end

function D.ownsBag(player,bag)
    return not bag or bag:getOutermostContainer()==player:getInventory()
end

function D.carriedItems(player,bag)
    local queue={{container=bag and bag:getInventory() or player:getInventory(),name=bag and bag:getDisplayName() or "Inventory"}}
    local ci,index,previous=1,0,nil
    return function()
        local source=queue[ci]
        if not source or not D.ownsBag(player,bag) then return nil,nil,true end
        local items=source.container:getItems()
        -- Depositing removes the current item and shifts the next one into its index.
        if previous and index<items:size() and items:get(index)==previous then index=index+1 end
        previous=nil
        if index>=items:size() then ci,index=ci+1,0 return end
        local item=items:get(index)
        previous=item
        if not bag and instanceof(item,"InventoryContainer") then
            queue[#queue+1]={container=item:getInventory(),name=item:getDisplayName()}
        end
        if not D.hiddenCarried(player,item) then return item,source.name end
    end
end

D.fullMessage="Disk is full."

-- Build 42 uses this value for food with no spoilage deadline.
local neverSpoils=1000000000

local function canAggregateFood(item)
    if item:hasModData() then
        -- Vanilla canned food stores its tooltip and display name in mod data.
        for key,value in pairs(item:getModData()) do
            if (key~="Tooltip" and key~="customName") or type(value)~="string" then return false end
        end
    end
    return true
end

function D.deposit(player, disk, item, slots, startSlot)
    local kind = item:getFullType()
    if D.hiddenCarried(player,item) or kind == D.type or D.capacity[kind] or instanceof(item,"AnimalInventoryItem") then
        return "This item cannot be stored on disk."
    end
    local food=instanceof(item,"Food")
    if food and (item:getOffAge()~=neverSpoils or item:getOffAgeMax()~=neverSpoils) then
        return "Perishable food cannot be stored on disk."
    end
    if instanceof(item,"InventoryContainer") and not item:getInventory():isEmpty() then
        return "Empty this bag before storing it."
    end
    local inv = item:getContainer()
    if not inv or item:getOutermostContainer() ~= player:getInventory() or
        player:isEquipped(item) then return "Unequip the item first." end
    local weight = math.floor(item:getUnequippedWeight() * 1000000 + 0.5)
    if weight < 0 then return D.fullMessage end
    if L.fit(disk, weight, 1) < 1 then
        if not slots then return D.fullMessage end
        for offset=1,#slots-1 do
            disk=D.disk(slots[(startSlot-1+offset)%#slots+1])
            if disk and L.fit(disk,weight,1)>0 then break end
        end
        if not disk or L.fit(disk,weight,1)<1 then return D.fullMessage end
    end
    local bulk = food and canAggregateFood(item) or
        (instanceof(item,"ComboItem") and not instanceof(item,"DrainableComboItem") and not item:hasModData())
    local ok, key = pcall(cjsDiskEncode, item, bulk)
    if not ok or not key then return "Cannot preserve this item on disk." end
    L.add(disk, key, {kind=kind, name=item:getDisplayName(), weight=weight, bulk=bulk}, 1)
    inv:Remove(item)
    cjsDiskRetire(item)
    return nil,key,disk
end

function D.withdraw(player, disk, key, requested, bag)
    local row = disk.rows[key]
    if not row or not D.ownsBag(player,bag) then return 0 end
    local inv = bag and bag:getInventory() or player:getInventory()
    local done = 0
    for i=1,math.min(requested,L.available(row),64) do
        local ok, item = pcall(cjsDiskDecode, key)
        if not ok or not item or item:getFullType() ~= row.kind then break end
        if not inv:hasRoomFor(player,item) then break end
        if row.bulk then item:setID(instanceItem(row.kind):getID()) end
        if not inv:AddItem(item) then break end
        L.remove(disk,key,1)
        done = done + 1
    end
    return done
end

LuaEventManager.AddEvent("OnCJSDiskPlaced")
LuaEventManager.AddEvent("OnCJSDiskRemoved")
local function placement(item,placed)
    for _,id in ipairs(item:getModData().diskSlots or {}) do
        local disk=D.disk(id)
        if disk and disk.shell and disk.placed~=placed then
            disk.placed=placed
            if D.onlineChanged then D.onlineChanged(disk,placed) end
        end
    end
end
Events.OnCJSDiskPlaced.Add(function(item) placement(item,true) end)
Events.OnCJSDiskRemoved.Add(function(item) placement(item,false) end)

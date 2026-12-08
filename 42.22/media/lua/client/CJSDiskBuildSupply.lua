require "CJSDiskDrive"
local D,L=CJSDiskDrive,CJSDiskLedger
local S={}
local online={}
local totals={}
local running=false
local queue={}
local records,sequence,player

local function changed(disk,key)
    local index=online[disk]
    if not index then return end
    local entry=index.keys[key]
    local row=disk.rows[key]
    if not entry then
        if not row or not (SBMEconomy.bankEligible(row.kind) or CJSPaintBank.isFinishSupply(row.kind) or row.kind=="Base.NailsBox") then return end
        local ok,item=pcall(cjsDiskDecode,key)
        if not ok or not item or item:getFullType()~=row.kind then return end
        local id,units=SBMReclaim.diskMaterial(player,item)
        if not id then return end
        entry={id=id,units=units,count=0}
        index.keys[key]=entry
        index.byType[id]=index.byType[id] or {}
        index.byType[id][key]=entry
    end
    local count=row and L.available(row)*entry.units or 0
    if count~=entry.count then
        local delta=count-entry.count
        totals[entry.id]=(totals[entry.id] or 0)+delta
        index.totals[entry.id]=(index.totals[entry.id] or 0)+delta
        entry.count=count
        S.revision=S.revision+1
    end
    if not row then
        index.keys[key]=nil
        index.byType[entry.id][key]=nil
    end
end

local function schedule()
    if not running then
        running=true
        Events.OnTick.Add(S.step)
    end
end

local function mount(disk,placed)
    if placed and not online[disk] then
        local index={keys={},byType={},totals={}}
        online[disk]=index
        if disk.size>0 then
            queue[#queue+1]={disk=disk,index=index,cursor=1}
            schedule()
        end
    elseif not placed and online[disk] then
        for id,n in pairs(online[disk].totals) do totals[id]=totals[id]-n end
        online[disk]=nil
    end
    S.revision=S.revision+1
end

function S.step()
    for work=1,32 do
        local job=queue[#queue]
        if job then
            local key=job.disk.keys[job.cursor]
            if key and online[job.disk]==job.index then
                changed(job.disk,key)
                job.cursor=job.cursor+1
            else queue[#queue]=nil end
        elseif sequence>0 then
            local disk=records["disk"..sequence]
            sequence=sequence-1
            if disk and disk.shell and disk.placed then mount(disk,true) end
        else
            Events.OnTick.Remove(S.step)
            running=false
            return
        end
    end
end

function S.ready()
    return sequence==0 and #queue==0
end

function S.count(id)
    return totals[id] or 0
end

function S.materialCounts()
    return pairs(totals)
end

function S.reserve(id,amount)
    if amount<=0 or amount>S.count(id) then return end
    local parts={}
    for disk,index in pairs(online) do
        for key,entry in pairs(index.byType[id] or {}) do
            local units=math.min(amount,entry.count)
            if units>0 then
                local n=math.ceil(units/entry.units)
                local row=disk.rows[key]
                L.hold(row,n)
                changed(disk,key)
                parts[#parts+1]={disk=disk,key=key,row=row,items=n,perItem=entry.units,units=units,id=id}
                amount=amount-units
                if amount==0 then return parts end
            end
        end
    end
end

local function storeRemainder(part,item,count)
    local weight=math.floor(item:getUnequippedWeight()*1000000+0.5)
    local bulk=item:getFullType()=="Base.Nails"
    local encoded,key=pcall(cjsDiskEncode,item,bulk)
    local fit=encoded and key and L.fit(part.disk,weight,count) or 0
    if fit>0 then
        L.add(part.disk,key,{kind=item:getFullType(),name=item:getDisplayName(),weight=weight,bulk=bulk},fit)
    end
    -- An opened nail box can weigh more than its packaged contents.
    for i=fit+1,count do player:getInventory():AddItem(i==count and item or instanceItem(item:getFullType())) end
end

function S.settle(parts,spent)
    for _,part in ipairs(parts) do
        local units=math.min(spent,part.units)
        spent=spent-units
        L.hold(part.row,-part.items)
        if units>0 then
            local n=math.ceil(units/part.perItem)
            local remainder=n*part.perItem-units
            L.remove(part.disk,part.key,n)
            if remainder>0 then
                if part.row.kind=="Base.NailsBox" then
                    storeRemainder(part,instanceItem(part.id),remainder)
                else
                    local item=cjsDiskDecode(part.key)
                    item:setCurrentUses(remainder)
                    storeRemainder(part,item,1)
                end
            end
            local empty=CJSUseBank.containers[part.row.kind]
            if empty then
                for i=1,math.floor(units/part.perItem) do storeRemainder(part,instanceItem(empty),1) end
            end
        else changed(part.disk,part.key) end
    end
end

Events.OnGameStart.Add(function()
    if running then Events.OnTick.Remove(S.step) end
    online,queue,totals,running={},{},{},false
    CJSBuildDiskSupply,D.onlineChanged,L.rowChanged=nil,nil,nil
    if isClient() or isServer() or not SBMReclaim or not SBMReclaim.diskMaterial then return end
    player=getPlayer()
    records=ModData.getOrCreate("cjsDiskStorage.v1")
    sequence=records.sequence or 0
    S.revision=0
    CJSBuildDiskSupply=S
    D.onlineChanged=mount
    L.rowChanged=changed
    if sequence>0 then schedule() end
end)

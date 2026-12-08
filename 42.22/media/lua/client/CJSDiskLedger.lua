local L = {revision=0}
CJSDiskLedger = L

local held={}
function L.available(row)
    return row.count-(held[row] or 0)
end

function L.hold(row,count)
    local n=(held[row] or 0)+count
    held[row]=n>0 and n or nil
    L.revision=L.revision+1
end

function L.create(capacity)
    return {capacity=capacity, used=0, rows={}, keys={}, size=0}
end

function L.fit(disk, weight, requested)
    if weight == 0 then return requested end
    return math.min(requested, math.floor((disk.capacity - disk.used) / weight))
end

function L.add(disk, key, row, amount)
    local existing = disk.rows[key]
    if existing then
        existing.count = existing.count + amount
    else
        disk.size = disk.size+1
        disk.keys[disk.size] = key
        disk.rows[key] = {name=row.name, kind=row.kind, weight=row.weight,
            bulk=row.bulk, count=amount, index=disk.size}
    end
    disk.revision = (disk.revision or 0) + 1
    L.revision = L.revision + 1
    disk.used = disk.used + row.weight * amount
    if L.rowChanged then L.rowChanged(disk,key) end
end

function L.remove(disk, key, amount)
    local row = disk.rows[key]
    disk.revision = (disk.revision or 0) + 1
    L.revision = L.revision + 1
    disk.used = disk.used - row.weight * amount
    row.count = row.count - amount
    if row.count == 0 then
        local last = disk.keys[disk.size]
        disk.keys[row.index] = last
        disk.rows[last].index = row.index
        disk.keys[disk.size] = nil
        disk.size = disk.size-1
        disk.rows[key] = nil
        if L.rowChanged and last~=key then L.rowChanged(disk,last) end
    end
    if L.rowChanged then L.rowChanged(disk,key) end
end

function L.move(source, target, key, requested)
    local row = source.rows[key]
    if source == target or not row then return 0 end
    local amount = L.fit(target, row.weight, math.min(L.available(row), requested))
    if amount > 0 then
        L.add(target, key, row, amount)
        L.remove(source, key, amount)
    end
    return amount
end

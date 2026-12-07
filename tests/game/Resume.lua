local pending = true
Events.OnMainMenuEnter.Add(function()
    if pending then
        pending = false
        MainScreen.continueLatestSave(MainScreen.latestSaveGameMode,MainScreen.latestSaveWorld)
    end
end)
Events.OnGameStart.Add(function()
    local p,D,L = getPlayer(),CJSDiskDrive,CJSDiskLedger
    local objects=p:getSquare():getWorldObjects()
    local drive
    for i=0,objects:size()-1 do
        if objects:get(i):getItem():getFullType()==D.type then drive=objects:get(i):getItem() end
    end
    assert(drive,"mounted drive did not survive process restart")
    local gearDisk=D.disk(D.slots(drive)[1])
    local gear
    for key,row in pairs(gearDisk.rows) do
        if row.kind=="Base.Hammer" then gear=cjsDiskDecode(key) end
    end
    assert(gear and gear:getCondition()==2 and gear:getModData().probe=="oak")
    local second=instanceItem(D.type)
    p:getSquare():AddWorldInventoryItem(second,0.25,0.25,0)
    local carried=assert(p:getInventory():getFirstTypeRecurse("CJSDigital.Disk65536"))
    assert(not D.insert(p,second,carried))
    local contents=assert(D.disk(D.slots(second)[1]))
    local key=contents.keys[1]
    local row=contents.rows[key]
    assert(row.count==13107200 and contents.used==contents.capacity)
    local ui=D.open(p,second)
    ui:scan()
    ui.list.selected=1
    ui.quantity:setText("128")
    ui:transfer(false)
    assert(ui.job)
    local done=ui.job()
    assert(not done)
    ui:close()
    assert(row.count==13107200-16)
    assert(p:getInventory():getItemCountRecurse("DiskProbe.Contact")==16)
    print("DISKPROBE PASS restart into another drive, mounted gear and interrupted withdrawal")
end)

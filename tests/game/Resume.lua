local pending = true
Events.OnMainMenuEnter.Add(function()
    if pending then
        pending = false
        MainScreen.continueLatestSave(MainScreen.latestSaveGameMode,MainScreen.latestSaveWorld)
    end
end)
Events.OnGameStart.Add(function()
    getGameTime():setTimeOfDay(12)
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
    local carried=assert(p:getInventory():getFirstTypeRecurse("CJSDigital.Disk16384"))
    assert(not D.insert(p,second,carried))
    local contents=assert(D.disk(D.slots(second)[1]))
    local key=contents.keys[1]
    local row=contents.rows[key]
    assert(row.count==16384000 and contents.used==contents.capacity)
    local ui=D.open(p,second)
    ui.right:step()
    ui.right.selected=ui.right.results[1]
    ui.quantity:setText("128")
    ui:withdraw()
    assert(ui.job)
    local done=ui.job()
    assert(not done)
    ui:close()
    assert(row.count==16384000-16)
    assert(p:getInventory():getItemCountRecurse("DiskProbe.Contact")==16)
    assert(not D.eject(p,drive,1))
    local inv=p:getInventory()
    local stages={{256,1024,"Emerald",4},{1024,4096,"Diamond",6},{4096,16384,"Amethyst",8}}
    local index,started,before=1,false,0
    local window,readyTick
    local tick=0
    local function upgrade()
        tick=tick+1
        local step=stages[index]
        local input,output="CJSDigital.Disk"..step[1],"CJSDigital.Disk"..step[2]
        local gem="Base."..step[3]
        if started then
            if inv:getItemCountRecurse(output)==before then return end
            assert(inv:getItemCountRecurse(input)==(index==1 and 1 or 0),"wrong number of disks consumed")
            assert(inv:getItemCountRecurse(gem)==0,"gem not consumed")
            if index==1 then assert(inv:getFirstTypeRecurse(input):getModData().diskKey,"populated disk consumed") end
            print("DISKPROBE completed upgrade to "..output)
            window:close()
            index,started,readyTick=index+1,false,nil
            if index>#stages then
                Events.OnTick.Remove(upgrade)
                assert(not D.insert(p,second,inv:getFirstTypeRecurse("CJSDigital.Disk256")))
                local preview=D.open(p,second)
                preview:openTransfer()
                assert(preview.transferMenu and preview.transferMenu.confirm.enable)
                local frames=0
                local function verifyRender()
                    frames=frames+1
                    if frames<12 then return end
                    Events.OnPostRender.Remove(verifyRender)
                    assert(preview.left.itemPool[1]:isVisible() and preview.right.itemPool[1]:isVisible())
                    print("DISKPROBE PASS restart, interrupted withdrawal, three gem upgrades and rendered terminal")
                end
                Events.OnPostRender.Add(verifyRender)
            end
            return
        end
        if not readyTick then
            p:setPerkLevelDebug(Perks.Electricity,step[4])
            local recipe=getScriptManager():getCraftRecipe("CJSDigital.MakeDisk"..step[2])
            for n=1,3 do inv:AddItem(input) end
            inv:AddItem(gem)
            ISEntityUI.OpenHandcraftWindow(p,nil,"*",true,recipe)
            window=ISEntityUI.GetWindowInstance(0,"HandcraftWindow")
            readyTick=tick+45
            return
        end
        if tick<readyTick then return end
        local recipe=getScriptManager():getCraftRecipe("CJSDigital.MakeDisk"..step[2])
        local panel=window.HandCraftPanel or window.handCraftPanel
        local logic=panel.logic
        panel:updateContainers(true)
        logic:setRecipe(recipe)
        local items=inv:getItems()
        for n=0,items:size()-1 do
            local item=items:get(n)
            if item:getFullType()==input or item:getFullType()==gem then
                if item:hasModData() and item:getModData().diskKey then
                    assert(not recipe:OnTestItem(item,p),"filled disk eligible for crafting")
                else
                    assert(recipe:OnTestItem(item,p))
                    logic:offerInputItem(item)
                end
            end
        end
        before=inv:getItemCountRecurse(output)
        local actions=ISEntityUI.HandcraftStartMultiple(p,logic,false,1,true)
        assert(actions and #actions==1,"could not queue "..output.." count="..inv:getItemCountRecurse(input).." gem="..inv:getItemCountRecurse(gem).." possible="..logic:getPossibleCraftCount(true))
        started=true
    end
    Events.OnTick.Add(upgrade)
end)

local loadingLabel,loadStart,loadDisk,cartTorch
local reopenStarted
local torchQueued
local function startPreviewBenchmark(disk)
    loadDisk=disk
    for i=1,20000 do CJSDiskLedger.add(disk,"preview"..i,{kind="DiskProbe.Contact",weight=0},1) end
    for i=1,128 do
        local screws=instanceItem("Base.Screws")
        screws:setName("Test screws "..i)
        CJSDiskLedger.add(disk,cjsDiskEncode(screws,false),{name=screws:getName(),kind=screws:getFullType(),weight=0},1)
    end
    loadStart=getTimestampMs()
end
local function addCartCraftSupplies(inv)
    local supplyCart=assert(inv:AddItem("SaucedCarts.ShoppingCart"))
    for n=1,2 do supplyCart:getInventory():AddItem("Base.ElectricWire") end
    cartTorch=supplyCart:getInventory():AddItem("Base.BlowTorch")
    cartTorch:setUseDelta(0.01)
    cartTorch:setCurrentUses(87)
    cartTorch:setFavorite(true)
    local input=getScriptManager():getCraftRecipe("DiskProbe.CartTorch"):getInputs():get(0)
    assert(not input:passesFavoriteTest(cartTorch),"torch protection missing outside drive")
end

local function checkLoadingIndicator(window,name)
    loadingLabel=nil
    for _,child in pairs(window:getChildren()) do
        if child.name==name then loadingLabel=child end
    end
    assert(loadingLabel and loadingLabel:isVisible(),"missing indexing indicator")
end

local function checkCraftRefresh(window,craftLogic,recipe)
    assert(not loadingLabel:isVisible(),"loading indicator stayed visible")
    craftLogic:setRecipe(getScriptManager():getCraftRecipe("DiskProbe.CartTorch"))
    assert(cartTorch:isFavorite() and cartTorch:getCurrentUses()==87)
    assert(craftLogic:getInputCount(craftLogic:getRecipe():getInputs():get(0))>=7,"missing favorite torch fuel")
    assert(craftLogic:canPerformCurrentRecipe(),"missing fueled cart torch")
    craftLogic:setRecipe(recipe)
    local panel=window.HandCraftPanel or window.handCraftPanel
    if panel.needUpdate then
        panel.lastPlayerMovingState=true
        panel:update()
        assert(craftLogic:canCharacterPerformRecipe(recipe),"movement refresh lost crafting supplies")
    end
end

local function finishTorchCraft(p,window)
    local logic=(window.HandCraftPanel or window.handCraftPanel).logic
    local recipe=getScriptManager():getCraftRecipe("DiskProbe.CartTorch")
    if not torchQueued then
        local destroy=getScriptManager():getCraftRecipe("DiskProbe.DestroyTorch"):getInputs():get(0)
        assert(not destroy:passesFavoriteTest(cartTorch),"whole torch lost favorite protection")
        logic:setRecipe(recipe)
        assert(#ISEntityUI.HandcraftStartMultiple(p,logic,false,1,true)==1)
        torchQueued=true
        return false
    end
    if #ISTimedActionQueue.getTimedActionQueue(p).queue>0 then return false end
    assert(cartTorch:getCurrentUses()==80 and cartTorch:isFavorite() and cartTorch:getContainer())
    window:close()
    assert(not recipe:getInputs():get(0):passesFavoriteTest(cartTorch))
    print("DISKPROBE cart torch spent seven uses, kept its star and regained vanilla protection")
    return true
end

local function testBagSelector(ui,p,inv,cart,bag,nail)
    local function chooseBag(label)
        ui.bagButton.onclick(ui,ui.bagButton)
        local context=getPlayerContextMenu(0)
        local opt=assert(context:getOptionFromName(label))
        opt.onSelect(opt.target,opt.param1)
        context:setVisible(false)
    end
    assert(not ui.bag)
    chooseBag(cart:getDisplayName())
    assert(ui.bag==cart)
    local marker=cart:getInventory():AddItem("Base.Pencil")
    marker:setName("Cart probe")
    ui.left.search:setText("")
    ui.left:reload()
    while ui.left.pending do ui.left:step() end
    assert(#ui.left.results==1 and ui.left.results[1].members[1]==marker)
    ui:depositAll()
    while ui.job do ui:prerender() end
    assert(not cart:getInventory():contains(marker) and bag:getInventory():contains(nail))
    ui.right.search:setText("Base.Pencil")
    ui.right:reload()
    while ui.right.pending do ui.right:step() end
    ui:withdraw(1,ui.right.results[1])
    while ui.job do ui:prerender() end
    assert(cart:getInventory():getItemCountRecurse("Base.Pencil")==1)
    ui:depositAll()
    while ui.job do ui:prerender() end
    local ballast={}
    local pencil=instanceItem("Base.Pencil")
    while cart:getInventory():hasRoomFor(p,pencil) do
        assert(#ballast<200)
        ballast[#ballast+1]=cart:getInventory():AddItem("Base.Sledgehammer")
    end
    ui.right:reload()
    while ui.right.pending do ui.right:step() end
    ui:withdraw(1,ui.right.results[1])
    while ui.job do ui:prerender() end
    while ui.right.pending do ui.right:step() end
    assert(ui.right.results[1].count==1 and not inv:getFirstTypeRecurse("Base.Pencil"))
    for _,weight in ipairs(ballast) do cart:getInventory():Remove(weight) end
    chooseBag("All")
    ui:withdraw(1,ui.right.results[1])
    while ui.job do ui:prerender() end
    local retrieved=assert(inv:getFirstTypeRecurse("Base.Pencil"))
    assert(retrieved:getContainer()==inv)
    inv:Remove(retrieved)
    ui.right.search:setText("")
    ui.right:reload()
end

Events.OnGameBoot.Add(function()
    debugScenarios.DiskProbe = {
        name="Disk storage",forceLaunch=true,startLoc={x=10835,y=10144,z=0},
        setSandbox=function() SandboxVars.Zombies=6 end,
        onStart=function()
            if getActivatedMods():contains("survivalBuildModeCjsTweaks") then
                Events.OnTick.Add(diskProbeBuildBuy)
                return
            end
            local D,L,p = CJSDiskDrive,CJSDiskLedger,getPlayer()
            local inv = p:getInventory()
            for _,kind in ipairs({"Drive","Disk128","Disk256","Disk512","Disk1024","Disk4096","Disk16384","Disk65536"}) do
                local item=assert(instanceItem("CJSDigital."..kind))
                assert(diskProbeModel(item),"missing 3D model for "..kind)
                diskProbeMeshReady(item:getWorldStaticModel())
            end
            local drive = assert(instanceItem(D.type))
            p:getSquare():AddWorldInventoryItem(drive,0.5,0.5,0)
            assert(D.near(p,drive))
            for _,n in ipairs({256,16384,16384}) do
                local item=assert(inv:AddItem("CJSDigital.Disk"..n))
                assert(not instanceof(item,"InventoryContainer"))
                assert(not D.insert(p,drive,item))
            end
            local slots=D.slots(drive)
            local disk=D.disk(slots[1])
            for i=1,2 do
                local item=assert(inv:AddItem("Base.Nails"))
                local err=D.deposit(p,disk,item)
                assert(not err,tostring(err))
            end
            local key,row
            for k,r in pairs(disk.rows) do key,row=k,r break end
            assert(row.count==2,"nails did not aggregate")
            assert(D.withdraw(p,disk,key,1)==1)
            local gear=assert(inv:AddItem("Base.Hammer"))
            gear:setCondition(2)
            gear:getModData().probe="oak"
            local err=D.deposit(p,disk,gear)
            assert(not err,tostring(err))
            for k,r in pairs(disk.rows) do
                if r.kind=="Base.Hammer" then
                    local restored=cjsDiskDecode(k)
                    assert(restored:getCondition()==2 and restored:getModData().probe=="oak")
                end
            end
            local id=slots[1]
            assert(not D.eject(p,drive,1))
            local diskItem=inv:getFirstTypeRecurse("CJSDigital.Disk256")
            assert(diskItem)
            assert(not D.insert(p,drive,diskItem))
            assert(D.disk(id)==disk)
            local big=D.disk(slots[1])
            local target=D.disk(slots[2])
            assert(not D.deposit(p,big,inv:AddItem("DiskProbe.Contact")))
            local bulkKey,bulkRow
            for k,r in pairs(big.rows) do bulkKey,bulkRow=k,r end
            L.add(big,bulkKey,bulkRow,9999999)
            local start=getTimestampMs()
            assert(L.move(big,target,bulkKey,10000000)==10000000)
            print("DISKPROBE ten million transfer ms="..(getTimestampMs()-start))
            assert(bulkRow.weight>0,"expected weighted test item")
            local remaining=L.fit(target,bulkRow.weight,100000000)
            L.add(target,bulkKey,bulkRow,remaining)
            print("DISKPROBE capacity="..target.capacity.." used="..target.used.." unit="..bulkRow.weight)
            assert(L.fit(target,bulkRow.weight,1)==0)
            local targetId=slots[2]
            start=getTimestampMs()
            diskProbeReload()
            print("DISKPROBE persistence ms="..(getTimestampMs()-start))
            assert(D.disk(targetId).rows[bulkKey].count==10000000+remaining)
            local frames={}
            local phase, previous = 1,nil
            local ui,craftLogic,scrapDisk,scrapKey,originalScrap,surfaceCount
            local recipeName="CJSDigital.MakeDisk256"
            local reads=0
            local lookup=D.disk
            local function frame()
                if not ui then
                    local start=getTimestampMs()
                    if getActivatedMods():contains("Viewpoint") then
                        local action=diskProbeViewpointAction(p,drive)
                        assert(action=="ContextMenu_CJSDiskOpen" and getText(action)=="Open disk panel")
                        assert(diskProbeViewpointAction(p,instanceItem(D.type))~="ContextMenu_CJSDiskOpen")
                        local open=D.open
                        D.open=function(player,item)
                            ui=open(player,item)
                            return ui
                        end
                        diskProbeViewpointUse(p,drive,action)
                        D.open=open
                        assert(ui and ui.drive==drive and diskProbeViewpointPopup(ui))
                        print("DISKPROBE Viewpoint use opened the aimed drive")
                    else
                        ui=D.open(p,drive)
                    end
                    assert(ui)
                    assert(#ui.slotButtons==8 and ui.slotButtons[1].selected)
                    for i,b in ipairs(ui.slotButtons) do
                        assert(b.width==b.height and b.width<=32 and b.y+b.height<=ui.titleHeight)
                        if i>1 then assert(b.x>=ui.slotButtons[i-1].x+b.width) end
                    end
                    local second=ui.slotButtons[2]
                    assert(second.diskIcon and second.usage=="100%" and not ui.slotButtons[8].enable)
                    local allRows=ui.right.results
                    second.onclick(ui,second)
                    assert(ui.slot==2 and second.selected and not ui.slotButtons[1].selected and ui.right.results==allRows)
                    assert(ui.label:find("16384.000 / 16384 weight",1,true))
                    local mounted=D.disk(D.slots(drive)[2])
                    local savedUsed=mounted.used
                    for _,case in ipairs({{7499,"74%",0.16},{7500,"75%",0.84},{9499,"94%",0.84},{9500,"95%",0.72}}) do
                        mounted.used=math.floor(mounted.capacity*case[1]/10000)
                        ui:updateLabel()
                        assert(second.usage==case[2] and second.activeColor.r==case[3])
                    end
                    mounted.used=savedUsed
                    ui.slotButtons[1].onclick(ui,ui.slotButtons[1])
                    ui.right:step()
                    print("DISKPROBE terminal open ms="..(getTimestampMs()-start))
                    local bag=assert(inv:AddItem("Base.Bag_NormalHikingBag"))
                    p:setWornItem(ItemBodyLocation.BACK,bag)
                    local cart=assert(inv:AddItem("SaucedCarts.ShoppingCart"))
                    p:setPrimaryHandItem(cart)
                    local needle=assert(cart:getInventory():AddItem("Base.Needle"))
                    local nail=assert(bag:getInventory():AddItem("Base.Nails"))
                    local attached=assert(inv:AddItem("Base.Hammer"))
                    p:setAttachedItem("Wrench Right",attached)
                    assert(p:isAttachedItem(attached))
                    local keyItem=assert(bag:getInventory():AddItem("Base.CarKey"))
                    local cosmetic=assert(inv:AddItem("TransmogDE.DiskProbeCosmetic"))
                    local favorite=assert(bag:getInventory():AddItem("Base.Needle"))
                    ui.leftDirty=false
                    ISInventoryPaneContextMenu.onFavorite({favorite},nil,true)
                    assert(ui.leftDirty,"favorite change did not refresh the carried pane")
                    for i=1,32 do cart:getInventory():AddItem("Base.Needle") end
                    ui.left:reload()
                    while ui.left.pending do ui.left:step() end
                    local seen={}
                    for _,e in ipairs(ui.left.results) do
                        for _,item in ipairs(e.members) do seen[item]=e.source end
                    end
                    assert(not seen[cart] and not seen[bag] and not seen[favorite])
                    assert(not seen[attached] and not seen[keyItem] and not seen[cosmetic])
                    assert(seen[nail] and seen[needle]==cart:getDisplayName())
                    ui.left.search:setText("Base.Needle")
                    ui.left:reload()
                    while ui.left.pending do ui.left:step() end
                    assert(#ui.left.results==1 and ui.left.results[1].count==33)
                    ui.left.itemPool[1]:onRightMouseUp()
                    local menu=getPlayerContextMenu(0)
                    local option=assert(menu:getOptionFromName("Deposit 1"))
                    assert(menu:getOptionFromName("Deposit all (33)"))
                    option.onSelect(option.target,option.param1,option.param2)
                    menu:setVisible(false)
                    assert(cart:getInventory():getItemCountRecurse("Base.Needle")==32)
                    while ui.left.pending do ui.left:step() end
                    local function contextAction(row,title)
                        row:onRightMouseUp()
                        local ctx=getPlayerContextMenu(0)
                        local opt=assert(ctx:getOptionFromName(title))
                        opt.onSelect(opt.target,opt.param1,opt.param2)
                        ctx:setVisible(false)
                    end
                    contextAction(ui.left.itemPool[1],"Deposit all (32)")
                    while ui.job do
                        local done=ui.job()
                        if done then ui.job=nil ui:refresh() end
                    end
                    assert(cart:getInventory():getItemCountRecurse("Base.Needle")==0)
                    assert(not cart:getInventory():contains(needle))
                    testBagSelector(ui,p,inv,cart,bag,nail)
                    p:setPrimaryHandItem(nil)
                    assert(D.hiddenCarried(p,cart) and D.deposit(p,D.disk(slots[1]),cart))
                    p:setPrimaryHandItem(cart)
                    assert(bag:getInventory():contains(favorite))
                    for _,name in ipairs({"Select A","Select A","Select B","Select C"}) do
                        local item=assert(inv:AddItem("Base.Nails"))
                        item:setName(name)
                    end
                    local function filtered(view)
                        view.search:setText("Select ")
                        view:reload()
                        while view.pending do view:step() end
                    end
                    local function click(view,index,shift,ctrl)
                        local oldShift,oldCtrl=isShiftKeyDown,isCtrlKeyDown
                        isShiftKeyDown=function() return shift end
                        isCtrlKeyDown=function() return ctrl end
                        view.itemPool[index]:onMouseDown()
                        isShiftKeyDown,isCtrlKeyDown=oldShift,oldCtrl
                    end
                    filtered(ui.left)
                    assert(#ui.left.results==3)
                    click(ui.left,1,false,false)
                    click(ui.left,3,true,false)
                    click(ui.left,2,false,true)
                    assert(ui.left:isMarked(ui.left.results[1]) and not ui.left:isMarked(ui.left.results[2]) and ui.left:isMarked(ui.left.results[3]))
                    ui.left.itemPool[1]:onRightMouseUp()
                    local ctx=getPlayerContextMenu(0)
                    local staleAction=assert(ctx:getOptionFromName("Deposit selected stacks"))
                    ctx:setVisible(false)
                    click(ui.left,2,false,true)
                    staleAction.onSelect(staleAction.target,staleAction.param1,staleAction.param2)
                    assert(not ui.job)
                    click(ui.left,2,false,true)
                    local limited=D.disk(slots[1])
                    local oldCapacity=limited.capacity
                    local spare=D.disk(slots[3])
                    local spareCapacity=spare.capacity
                    spare.capacity=spare.used
                    limited.capacity=limited.used+math.floor(ui.left.results[1].weight*1000000+0.5)
                    ui:deposit(false)
                    while ui.job do ui:prerender() end
                    assert(ui.message:find("1 selected items deposited. 2 skipped.",1,true))
                    limited.capacity=oldCapacity
                    filtered(ui.left)
                    click(ui.left,1,false,false)
                    click(ui.left,3,false,true)
                    ui:deposit(false)
                    while ui.job do ui:prerender() end
                    filtered(ui.right)
                    assert(#ui.right.results==2 and ui.right.results[1].count==2)
                    click(ui.right,1,false,true)
                    click(ui.right,2,false,true)
                    ui.right.itemPool[2]:onRightMouseUp()
                    local selectedMenu=getPlayerContextMenu(0)
                    local selectedAction=assert(selectedMenu:getOptionFromName("Withdraw selected stacks"))
                    selectedAction.onSelect(selectedAction.target,selectedAction.param1,selectedAction.param2)
                    selectedMenu:setVisible(false)
                    while ui.job do ui:prerender() end
                    filtered(ui.left)
                    assert(#ui.left.results==3 and ui.left.results[1].count==2)
                    filtered(ui.right)
                    assert(#ui.right.results==0)
                    print("DISKPROBE multi-select transferred complete stacks in both directions")
                    local transferAll
                    for _,child in pairs(ui:getChildren()) do
                        if child.title=="Transfer all" then transferAll=child break end
                    end
                    assert(transferAll and transferAll:isVisible())
                    for i=1,24 do cart:getInventory():AddItem("Base.Nails") end
                    ui.slotButtons[2].onclick(ui,ui.slotButtons[2])
                    transferAll.onclick(ui,transferAll)
                    while ui.job do ui:prerender() end
                    assert(spare.used==spare.capacity and limited.used>0)
                    assert(cart:getInventory():getItemCountRecurse("Base.Nails")==0)
                    spare.capacity=spareCapacity
                    ui.slotButtons[1].onclick(ui,ui.slotButtons[1])
                    local dest=D.disk(slots[1])
                    local function storeCan(heat)
                        local can=assert(inv:AddItem("Base.TinnedBeans"))
                        can:setHeat(heat)
                        local err,key=D.deposit(p,dest,can)
                        assert(not err)
                        return key
                    end
                    local coldKey=storeCan(0.5)
                    local copyKey=storeCan(0.5)
                    assert(copyKey==coldKey and dest.rows[coldKey].count==2,"identical cans did not aggregate")
                    assert(storeCan(1.5)~=coldKey)
                    assert(D.withdraw(p,dest,coldKey,2)==2)
                    local cans=inv:getItemsFromFullType("Base.TinnedBeans")
                    assert(cans:size()==2 and cans:get(0):getID()~=cans:get(1):getID())
                    inv:Remove(cans:get(0))
                    inv:Remove(cans:get(1))
                    local sealed=assert(inv:AddItem("Base.TinnedBeans"))
                    sealed:getModData().probe="pantry"
                    local err,sealedKey=D.deposit(p,dest,sealed)
                    assert(not err and D.withdraw(p,dest,sealedKey,1)==1)
                    assert(inv:getFirstTypeRecurse("Base.TinnedBeans"):getModData().probe=="pantry")
                    local opened=assert(bag:getInventory():AddItem("Base.OpenBeans"))
                    assert(D.deposit(p,dest,opened)=="Perishable food cannot be stored on disk.")
                    local dry=assert(bag:getInventory():AddItem("Base.DriedBlackBeans"))
                    local nailKey=cjsDiskEncode(nail,true)
                    local before=dest.rows[nailKey] and dest.rows[nailKey].count or 0
                    transferAll.onclick(ui,transferAll)
                    while ui.job do ui:prerender() end
                    assert(dest.rows[nailKey].count>=before and before>=25)
                    assert(bag:getInventory():contains(opened) and not bag:getInventory():contains(dry))
                    assert(inv:getItemCountRecurse("Base.TinnedBeans")==0)
                    print("DISKPROBE pantry food round trip and bulk deposit preserved spoilage rules")
                    assert(not bag:getInventory():contains(nail) and cart:getInventory():getItemCountRecurse("Base.Nails")==0)
                    assert(bag:getInventory():contains(favorite) and bag:getInventory():contains(keyItem))
                    assert(inv:contains(cosmetic) and p:isAttachedItem(attached) and inv:contains(attached))
                    assert(p:getWornItems():contains(bag) and p:getPrimaryHandItem()==cart)
                    print("DISKPROBE transfer all preserved hidden items and deposited nested supplies")
                    for i=1,4 do
                        local wire=inv:AddItem("Base.ElectricWire")
                        wire:getModData().wireNumber=i
                        assert(not D.deposit(p,D.disk(slots[i<=2 and 1 or 3]),wire))
                    end
                    ui.right.search:setText("Electrical Wire")
                    ui.right:reload()
                    while ui.right.pending do ui.right:step() end
                    local group=ui.right.results[1]
                    assert(#ui.right.results==1 and group.count==4 and #group.members==4)
                    local first=group.members[1]
                    local extra=first.disk.rows[first.key]
                    L.add(first.disk,first.key,extra,1)
                    ui.right:updateCount(first.disk,first.key)
                    local snapshot=ui.right.results
                    ui:withdraw(1,group)
                    while ui.job do ui:prerender() end
                    assert(ui.right.results==snapshot and group.count==4)
                    inv:Remove(assert(inv:getFirstTypeRecurse("Base.ElectricWire")))
                    local withdraw=D.withdraw
                    D.withdraw=function(character,disk,key,wanted)
                        if key==first.key then return 0 end
                        return withdraw(character,disk,key,wanted)
                    end
                    ui:withdraw(1,group)
                    while ui.job do ui:prerender() end
                    D.withdraw=withdraw
                    local recovered=assert(inv:getFirstTypeRecurse("Base.ElectricWire"))
                    assert(not D.deposit(p,first.disk,recovered))
                    ui.right:reload()
                    while ui.right.pending do ui.right:step() end
                    group=ui.right.results[1]
                    assert(group.count==4)
                    ui.right.selected=group
                    ui.quantity:setText("4")
                    local oldWidth=ui.width
                    ui.grip:resize(-24,-12)
                    ui:prerender()
                    assert(ui.width<oldWidth and ui.right.selected==group)
                    assert(ui.right.search:getInternalText()=="Electrical Wire" and ui.quantity:getInternalText()=="4")
                    local transfer
                    for _,child in pairs(ui:getChildren()) do
                        if child.title=="Transfer" then transfer=child break end
                    end
                    assert(transfer and transfer:isVisible())
                    transfer.onclick(transfer.target,transfer)
                    local dialog=assert(ui.transferMenu)
                    dialog.cancel.onclick(dialog,dialog.cancel)
                    assert(not ui.transferMenu and not ui.job)
                    transfer.onclick(transfer.target,transfer)
                    dialog=assert(ui.transferMenu)
                    local function pick(control,index)
                        control.onclick(dialog,control)
                        local ctx=getPlayerContextMenu(0)
                        local option=assert(ctx:getOptionFromName("Slot "..index))
                        option.onSelect(option.target,option.param1,option.param2)
                        ctx:setVisible(false)
                    end
                    pick(dialog.source,3)
                    pick(dialog.destination,3)
                    assert(not dialog.confirm.enable)
                    local source,target=D.disk(slots[3]),D.disk(slots[2])
                    local original={}
                    for key,row in pairs(source.rows) do
                        if row.kind~="Base.ElectricWire" then original[key]=row.count end
                    end
                    L.remove(target,bulkKey,3)
                    L.add(source,bulkKey,bulkRow,5)
                    local overflow=D.disk(slots[1])
                    local capacity=overflow.capacity
                    overflow.capacity=overflow.used+bulkRow.weight
                    pick(dialog.destination,2)
                    dialog.confirm.onclick(dialog,dialog.confirm)
                    while ui.job do ui:prerender() end
                    assert(source.rows[bulkKey].count==1 and target.used==target.capacity and overflow.rows[bulkKey].count==1)
                    assert(ui.message:find("Remaining items did not fit",1,true))
                    overflow.capacity=capacity
                    ui:openTransfer()
                    dialog=ui.transferMenu
                    pick(dialog.source,3)
                    pick(dialog.destination,1)
                    assert(dialog.confirm.enable)
                    dialog.confirm.onclick(dialog,dialog.confirm)
                    assert(not ui.transferMenu and ui.job)
                    while ui.job do ui:prerender() end
                    while ui.right.pending do ui.right:step() end
                    assert(ui.right.results[1].count==4 and not D.disk(slots[3]).rows[group.members[4].key])
                    assert(source.size==0 and D.disk(slots[1]).rows[bulkKey].count==2)
                    L.remove(D.disk(slots[1]),bulkKey,2)
                    for key,count in pairs(original) do assert(L.move(D.disk(slots[1]),source,key,count)==count) end
                    contextAction(ui.right.itemPool[1],"Withdraw all (4)")
                    while ui.job do ui:prerender() end
                    local markers={}
                    for i=1,4 do
                        local wire=assert(inv:getFirstTypeRecurse("Base.ElectricWire"))
                        local marker=wire:getModData().wireNumber
                        assert(marker and not markers[marker])
                        markers[marker]=true
                        wire:getContainer():Remove(wire)
                    end
                    ui.quantity:setText("1")
                    ui.right.search:setText("")
                    print("DISKPROBE grouped four distinct wires across two disks, resized, moved and restored all variants")
                    local synthetic=D.disk(slots[1])
                    for i=1,20000 do
                        L.add(synthetic,"search"..i,{name="Fixture "..i,kind="DiskProbe.Contact",weight=1},1)
                    end
                    ui.right.order="weight"
                    ui.right.descending=true
                    ui.right:reload()
                    ui.right:step()
                    assert(#ui.right.dataSource>0,"empty pane during broad query")
                    local peak=0
                    while ui.right.pending do
                        local t=getTimestampMs()
                        ui.right:step()
                        peak=math.max(peak,getTimestampMs()-t)
                    end
                    for i=2,#ui.right.results do assert(ui.right.results[i-1].weight>=ui.right.results[i].weight) end
                    print("DISKPROBE broad sort rows="..#ui.right.results.." max batch ms="..peak)
                    for attempt=1,3 do
                        ui.right.search:setText("fixture 20000")
                        ui:refresh()
                        local steps,peak=0,0
                        while ui.right.pending do
                            local t=getTimestampMs()
                            ui.right:step()
                            peak=math.max(peak,getTimestampMs()-t)
                            steps=steps+1
                        end
                        assert(steps>=200 and #ui.right.results==1)
                        print("DISKPROBE 20000 distinct late search steps="..steps.." max batch ms="..peak)
                    end
                    for i=1,20000 do L.remove(synthetic,"search"..i,1) end
                    ui.right.search:setText("contact")
                    ui:refresh()
                    ui.right:step()
                    assert(#ui.right.results==1 and ui.right.results[1].key==bulkKey)
                    ui.right.itemPool[1]:onRightMouseUp()
                    local stale=assert(getPlayerContextMenu(0):getOptionFromName("Withdraw 1"))
                    getPlayerContextMenu(0):setVisible(false)
                    ui:close()
                    stale.onSelect(stale.target,stale.param1,stale.param2,stale.param3)
                    assert(not ui.job,"closed panel accepted a withdrawal")
                    local recipe=assert(getScriptManager():getCraftRecipe("CJSDigital.MakeDisk256"))
                    for _,step in ipairs({{256,2},{1024,4},{4096,6},{16384,8}}) do
                        local r=assert(getScriptManager():getCraftRecipe("CJSDigital.MakeDisk"..step[1]))
                        p:setPerkLevelDebug(Perks.Electricity,step[2]-1)
                        assert(not r:characterHasRequiredSkills(p))
                        p:setPerkLevelDebug(Perks.Electricity,step[2])
                        assert(r:characterHasRequiredSkills(p))
                    end
                    p:setPerkLevelDebug(Perks.Electricity,2)
                    local testDisk=D.disk(slots[1])
                    for n=1,4 do assert(not D.deposit(p,testDisk,inv:AddItem("Base.ElectronicsScrap"))) end
                    scrapDisk=testDisk
                    for key,row in pairs(testDisk.rows) do
                        if row.kind=="Base.ElectronicsScrap" then scrapKey,originalScrap=key,row.count break end
                    end
                    assert(originalScrap==4)
                    getGameTime():setTimeOfDay(0)
                    addCartCraftSupplies(inv)
                    assert(D.hidden("Base.CarKey") and D.hidden("Base.KeyRing") and D.hidden("TransmogDE.Hide_Everything"))
                    assert(not D.hidden("Base.ElectronicsScrap"))
                    startPreviewBenchmark(testDisk)
                    local window=assert(D.openCrafting(p,drive))
                    checkLoadingIndicator(window,"Indexing crafting recipes...")
                    craftLogic=(window.HandCraftPanel or window.handCraftPanel).logic
                    craftLogic:setRecipe(recipe)
                    assert(craftLogic:getIsoObject()==drive:getWorldItem())
                    return
                end
                if craftLogic then
                    local recipe=getScriptManager():getCraftRecipe(recipeName)
                    craftLogic:setRecipe(recipe)
                    if not craftLogic:canCharacterPerformRecipe(recipe) then return end
                    assert(inv:getItemCountRecurse("Base.ElectronicsScrap")==0,"browsing withdrew disk items")
                    local window=ISEntityUI.GetWindowInstance(0,"HandcraftWindow")
                    if loadStart then
                        print("DISKPROBE first drive open ms="..(getTimestampMs()-loadStart))
                        loadStart=nil
                        window:close()
                        reopenStarted=getTimestampMs()
                        window=assert(D.openCrafting(p,drive))
                        checkLoadingIndicator(window,"Loading disk ingredients...")
                        craftLogic=(window.HandCraftPanel or window.handCraftPanel).logic
                        craftLogic:setRecipe(recipe)
                        return
                    end
                    if reopenStarted then
                        print("DISKPROBE second drive open ms="..(getTimestampMs()-reopenStarted))
                        reopenStarted=nil
                    end
                    checkCraftRefresh(window,craftLogic,recipe)
                    local quantity=surfaceCount and 10 or 1
                    if window.HandCraftPanel then
                        local controls=window.HandCraftPanel.craftActionPanel
                        if surfaceCount then
                            controls.quantityInput:setText("10")
                            assert(craftLogic:getPossibleCraftCount(true)>=10,"batch preview missing ingredients")
                        end
                        controls:onCraftButtonClick()
                    else
                        assert(#ISEntityUI.HandcraftStartMultiple(p,craftLogic,false,quantity,true)==quantity)
                    end
                    craftLogic=nil
                    print("DISKPROBE queued "..recipeName.." using disk ingredients")
                    return
                end
                if not previous then
                    if inv:getItemCountRecurse("CJSDigital.Disk256")==0 then return end
                    if not surfaceCount then
                        assert(not scrapDisk.rows[scrapKey],"craft did not consume four disk scrap")
                        for n=1,4 do
                            local err,key=D.deposit(p,scrapDisk,inv:AddItem("Base.ElectronicsScrap"))
                            assert(not err)
                            scrapKey=key
                        end
                        for n=1,10 do
                            local marked=inv:AddItem("Base.ElectronicsScrap")
                            marked:getModData().probeIngredient=true
                            local err,key=D.deposit(p,scrapDisk,marked)
                            assert(not err and key)
                        end
                        local window=ISEntityUI.GetWindowInstance(0,"HandcraftWindow")
                        craftLogic=(window.HandCraftPanel or window.handCraftPanel).logic
                        recipeName="DiskProbe.DriveSurface"
                        surfaceCount=inv:getItemCountRecurse("Base.Nails")
                        return
                    end
                    local made=inv:getItemCountRecurse("Base.Nails")-surfaceCount
                    if made<10 then
                        assert(#ISTimedActionQueue.getTimedActionQueue(p).queue>0,"batch ended after "..made.." crafts")
                        return
                    end
                    assert(made==10 and scrapDisk.rows[scrapKey].count==4)
                    for key,row in pairs(scrapDisk.rows) do
                        assert(row.kind~="Base.ElectronicsScrap" or key==scrapKey)
                    end
                    if not finishTorchCraft(p,ISEntityUI.GetWindowInstance(0,"HandcraftWindow")) then return end
                    for i=1,20000 do L.remove(loadDisk,"preview"..i,1) end
                    print("DISKPROBE ten surface crafts completed at midnight with four unselected scrap preserved")
                    assert(not D.eject(p,drive,1))
                    local carried=inv:getFirstTypeRecurse("CJSDigital.Disk16384")
                    assert(carried and not instanceof(carried,"InventoryContainer"))
                    getPlayerInventory(0):setVisible(true)
                    D.disk=function(id) reads=reads+1 return lookup(id) end
                    setGameSpeed(1)
                end
                local now=getTimestampMs()
                if #frames%15==0 then getPlayerInventory(0).inventoryPane:refreshContainer() end
                if previous then table.insert(frames,now-previous) end
                previous=now
                if #frames>=90 then
                    table.sort(frames)
                    print("DISKPROBE carried "..(phase<=4 and "control" or "full").." speed="..getGameSpeed().." p50="..frames[45].." p95="..frames[86].." max="..frames[90])
                    phase=phase+1
                    assert(reads==0,"ejected disk traversed storage")
                    if phase>8 then
                        for _,kind in ipairs({"Drive","Disk128","Disk256","Disk512","Disk1024","Disk4096","Disk16384","Disk65536"}) do
                            assert(diskProbeMeshReady(instanceItem("CJSDigital."..kind):getWorldStaticModel()),"unloaded mesh "..kind)
                        end
                        D.disk=lookup
                        Events.OnPostRender.Remove(frame)
                        assert(inv:getItemCountRecurse("CJSDigital.Disk256")==1,"missing crafted disk")
                        assert(inv:getItemCountRecurse("Base.ElectronicsScrap")==0,"scrap not consumed")
                        assert(inv:getItemCountRecurse("Base.ElectricWire")==0,"wire not consumed")
                        print("DISKPROBE crafted 256 disk at Electrical 2 and checked all four skill gates")
                        getGameTime():setTimeOfDay(12)
                        diskProbeSave()
                        print("DISKPROBE SAVED")
                        return
                    end
                    if phase==5 then
                        assert(not D.insert(p,drive,inv:getFirstTypeRecurse("CJSDigital.Disk16384")))
                        assert(not D.eject(p,drive,1))
                        reads=0
                    end
                    setGameSpeed((phase-1)%4+1)
                    frames={}
                end
            end
            Events.OnPostRender.Add(frame)
        end
    }
    getDebugOptions():setBoolean("DebugScenario.ForceLaunch",true)
end)

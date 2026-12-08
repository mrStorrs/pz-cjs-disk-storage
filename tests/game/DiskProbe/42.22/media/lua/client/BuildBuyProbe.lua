function diskProbeBuildBuy()
    Events.OnTick.Remove(diskProbeBuildBuy)
    local p,D,L,E,S=getPlayer(),CJSDiskDrive,CJSDiskLedger,SBMEconomy,CJSBuildDiskSupply
    assert(S,"disk integration did not load")
    local square=getCell():getGridSquare(p:getX()+8,p:getY(),p:getZ())
    local function drive()
        local item=instanceItem(D.type)
        square:AddWorldInventoryItem(item,0.5,0.5,0)
        assert(not D.near(p,item))
        assert(not D.insert(p,item,p:getInventory():AddItem("CJSDigital.Disk16384")))
        return item,D.disk(D.slots(item)[1])
    end
    local first,a=drive()
    local second,b=drive()
    local function add(disk,id,count)
        local err,key=D.deposit(p,disk,p:getInventory():AddItem(id))
        assert(not err,err)
        if count>1 then L.add(disk,key,disk.rows[key],count-1) end
        return key
    end
    local id="Base.Nails"
    add(a,id,7)
    add(b,id,7)
    while not S.ready() do S.step() end
    assert(S.count(id)==14,"expected both remote disks")
    assert(E.deposit(p,id,2))
    SBMInterface.open()
    local panel=assert(SBMInterface.instance)
    add(a,"Base.Pencil",1)
    panel.bankOpen=true
    local function checkResources(expectedNails,expectedWire)
        panel:refresh()
        local nails,wire=0,0
        for _,row in ipairs(panel.bankRows) do
            assert(row.material.id~="Base.Pencil")
            if row.material.id==id then nails=nails+row.count end
            if row.material.id=="Base.Wire" then wire=wire+row.count end
        end
        assert(nails==expectedNails and wire==expectedWire)
        panel.regions={}
        panel:bankPanel(900,700)
        local controls={}
        for _,region in ipairs(panel.regions) do controls[region.id]=true end
        assert((controls["collectX/"..id]==true)==(expectedNails>0))
        for _,n in ipairs({1,10}) do
            assert(not controls["collect/"..n.."/Base.Wire"])
            assert((controls["collect/"..n.."/"..id]==true)==(E.bankCount(p,id)>0))
        end
    end
    checkResources(16,0)
    local function prompt()
        for _,region in ipairs(panel.regions) do
            if region.id=="collectX/"..id then
                local x,y=region.x+2,region.y+2
                panel:onMouseDown(x,y)
                panel:onMouseUp(x,y)
                return assert(panel.withdrawDialog)
            end
        end
    end
    local dialog=prompt()
    assert(not dialog.validateFunc(nil,"0") and not dialog.validateFunc(nil,"17"))
    dialog:onClick(dialog.no)
    assert(S.count(id)==14 and E.bankCount(p,id)==2)
    local inv=p:getInventory()
    local initial=inv:getCountTypeRecurse(id)
    dialog=prompt()
    dialog.entry:setText("13")
    dialog:onClick(dialog.yes)
    local function afterWithdrawal()
        if panel.withdrawing then return end
        Events.OnTick.Remove(afterWithdrawal)
        assert(inv:getCountTypeRecurse(id)==initial+13)
        assert(S.count(id)==3 and E.bankCount(p,id)==0)
        add(a,id,11)
        assert(E.deposit(p,id,2))
        local actual
        for _,candidate in ipairs(E.catalog) do
            if candidate.recipe and candidate.materials and candidate.materials[id] then actual=candidate;break end
        end
        assert(actual,"no native nail recipe")
        local quote=panel:details(actual)
        assert(quote.bank[id]>0 and panel:summary(actual):find(getItemNameFromFullType(id).." 16",1,true))
        local entry={id="DiskProbeBuild",materials={[id]=12}}
        E.catalog[#E.catalog+1]=entry
        assert(E.quote(p,entry).bankUnits==12)
        local ticket=assert(E.prepare(p,entry))
        assert(S.count(id)==4 and E.bankCount(p,id)==0)
        E.finish(ticket,false)
        assert(S.count(id)==14 and E.bankCount(p,id)==2)
        ticket=assert(E.prepare(p,entry))
        E.finish(ticket,true)
        E.finish(ticket,true)
        assert(S.count(id)==4 and E.bankCount(p,id)==0)
        local key=add(a,"Base.Wire",1)
        local uses=cjsDiskDecode(key):getCurrentUses()
        checkResources(4,uses)
        assert(uses>1 and S.count("Base.Wire")==uses)
        local another=p:getInventory():AddItem("Base.Wire")
        local partial=another:getMaxUses()-1
        another:setCurrentUses(partial)
        assert(not D.deposit(p,b,another))
        local need=uses+partial
        local recipe={getInputs=function() return {get=function() return {getAmount=function() return need end} end} end}
        local wireEntry={carriedInputs={{uses=true,label="Wire",index=0}}}
        local loan=assert(CJSUseBank.reserve(p,wireEntry,recipe))
        assert(#loan.items==2 and S.count("Base.Wire")==0)
        CJSUseBank.release(loan)
        assert(S.count("Base.Wire")==need)
        local finish
        for _,candidate in ipairs(SBMPaint.entries) do
            if not candidate.wallpaper and candidate.itemType then finish=candidate;break end
        end
        local paintKey=add(b,finish.itemType,1)
        local paintUses=cjsDiskDecode(paintKey):getCurrentUses()
        local paintTicket=assert(E.preparePaint(p,finish))
        E.finish(paintTicket,false)
        assert(S.count(finish.itemType)==paintUses)
        paintTicket=assert(E.preparePaint(p,finish))
        E.finish(paintTicket,true)
        assert(S.count(finish.itemType)==paintUses-1)
        assert(D.withdraw(p,b,cjsDiskEncode(another,false),1)==1)
        local parts=assert(S.reserve("Base.Wire",1))
        S.settle(parts,1)
        assert(S.count("Base.Wire")==uses-1)
        local world=first:getWorldItem()
        world:removeFromWorld()
        assert(S.count("Base.Wire")==uses-1,"chunk unload took drive offline")
        world:removeFromSquare()
        assert(S.count("Base.Wire")==0,"pickup left drive online")
        first:setWorldItem(nil)
        square:AddWorldInventoryItem(first,0.5,0.5,0)
        while not S.ready() do S.step() end
        assert(S.count("Base.Wire")==uses-1,"replacement did not reconnect")
        assert(not D.eject(p,first,1))
        assert(S.count("Base.Wire")==0)
        checkResources(S.count(id),0)
        add(b,"Base.Nails",1000000)
        p:getModData().diskProbeNails=S.count(id)
        diskProbeSave()
        print("DISKPROBE BuildBuy SAVED")
    end
    Events.OnTick.Add(afterWithdrawal)
end

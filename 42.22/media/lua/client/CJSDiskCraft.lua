require "CJSDiskDrive"
local D,L=CJSDiskDrive,CJSDiskLedger
local session
local demand,filters
local lastScan
local openingBudgetMs=16
local query="InHandCraft;AnySurfaceCraft"

-- Bound the native recipe preview by one recipe's demand per ingredient type.
local function catalogue()
    local recipes=CraftRecipeManager.queryRecipes(query)
    local needs,seen,amounts={},{},{}
    local r,i,k=0,0,0
    local rules={}
    local inputs,types,amount,input,recipe
    return function()
        local deadline=getTimestampMs()+openingBudgetMs
        for work=1,65536 do
            if work%32==0 and getTimestampMs()>=deadline then return end
            if types and k<types:size() then
                local kind=types:get(k):getFullName()
                k=k+1
                rules[kind]=rules[kind] or {}
                table.insert(rules[kind],{input=input,recipe=recipe})
                if seen[kind]~=r then seen[kind],amounts[kind]=r,0 end
                amounts[kind]=amounts[kind]+amount
                needs[kind]=math.max(needs[kind] or 0,amounts[kind])
            elseif inputs and i<inputs:size() then
                input=inputs:get(i)
                i=i+1
                types=nil
                if input:getResourceType()==ResourceType.Item then
                    types,k=input:getPossibleInputItems(),0
                    amount=math.max(1,input:getIntAmount(),input:getIntMaxAmount())
                end
            elseif r<recipes:size() then
                recipe=recipes:get(r)
                inputs,i,types=recipe:getInputs(),0,nil
                r=r+1
            else
                demand,filters=needs,rules
                return true
            end
        end
    end
end

local function current(s)
    return session==s and D.near(s.player,s.drive)
end

local function addCarts(s,list)
    if not s.carts then return end
    for i=0,s.carts:size()-1 do
        local cart=s.carts:get(i)
        if D.ownsBag(s.player,cart) and not list:contains(cart:getInventory()) then
            list:add(cart:getInventory())
        end
    end
    local held=SaucedCarts.getHeldCart(s.player)
    if held and not list:contains(held:getInventory()) then list:add(held:getInventory()) end
end

local function accessible(s)
    local list=ISInventoryPaneContextMenu.getContainers(s.player)
    if not list:contains(s.player:getInventory()) then list:add(s.player:getInventory()) end
    addCarts(s,list)
    return list
end

local function refresh(s)
    local panel=s.panel
    panel.logic:setIsoObject(s.world)
    panel:updateContainers(true)
    panel.logic:refresh()
    if panel.updateRecipeDisplay then panel:updateRecipeDisplay() end
end

local function rebuild(s)
    local slot,index=1,1
    local published=ItemContainer.new()
    local refs,coverage={},{}
    local slots=D.slots(s.drive)
    local scan=lastScan
    local counting=not scan or scan.slots~=slots or scan.revision~=L.revision
    if counting then
        scan={slots=slots,revision=L.revision,stock={},single={},keys={}}
        lastScan=nil
    end
    local stock,single,complete=scan.stock,scan.single,{}
    local keys,key,row,disk,id,pending,ruleIndex,applicable,remaining,added
    return function()
        local deadline=getTimestampMs()+(s.preview and 2 or openingBudgetMs)
        for work=1,65536 do
            if work%8==0 and getTimestampMs()>=deadline then return end
            if ruleIndex then
                local rule=filters[row.kind][ruleIndex]
                if rule then
                    ruleIndex=ruleIndex+1
                    local need=demand[row.kind]-(coverage[rule] or 0)
                    if need>0 and rule.input:canUseItem(pending,s.player) and rule.recipe:OnTestItem(pending,s.player) then
                        applicable[#applicable+1]=rule
                        remaining=math.max(remaining,math.min(L.available(row),need))
                    end
                else
                    ruleIndex=nil
                end
            elseif remaining and remaining>0 then
                local item=pending
                if not item then
                    local ok,copy=pcall(cjsDiskDecode,key)
                    if ok then item=copy end
                end
                pending=nil
                if item then
                    if row.bulk then item:setID(instanceItem(row.kind):getID()) end
                    item:setContainer(published)
                    published:getItems():add(item)
                    refs[item]={disk=disk,id=id,key=key}
                    added=added+1
                end
                remaining=remaining-1
            elseif applicable and #applicable>0 then
                local rule=table.remove(applicable)
                coverage[rule]=(coverage[rule] or 0)+added
                if coverage[rule]>=demand[row.kind] then
                    complete[row.kind]=(complete[row.kind] or 0)+1
                end
            elseif slots[slot] then
                if id~=slots[slot] then
                    id=slots[slot]
                    disk=D.disk(id)
                    if counting then
                        scan.keys[slot]={}
                        keys=disk and disk.keys
                    else
                        keys=scan.keys[slot]
                    end
                end
                key=keys and keys[index]
                if key then
                    row=disk.rows[key]
                    index=index+1
                    if counting then
                        if demand[row.kind] then
                            local available=L.available(row)
                            if available>0 then
                                local candidates=scan.keys[slot]
                                candidates[#candidates+1]=key
                                single[row.kind]=stock[row.kind]==nil
                                stock[row.kind]=(stock[row.kind] or 0)+available
                            end
                        end
                    elseif filters[row.kind] and complete[row.kind]~=#filters[row.kind] and L.available(row)>0 and not D.hidden(row.kind) then
                        local ok,item=pcall(cjsDiskDecode,key)
                        if ok and item then
                            pending,added=item,0
                            -- Native crafting tests these candidates. Compare variants only when the preview must omit some.
                            if single[row.kind] or stock[row.kind]<=demand[row.kind] then
                                remaining=math.min(L.available(row),demand[row.kind])
                                applicable=nil
                            else
                                ruleIndex,applicable,remaining=1,{},0
                            end
                        end
                    end
                else slot,index=slot+1,1 end
            elseif counting then
                -- Cache only ledger keys and counts. Recipe predicates and item instances are fresh on every open.
                lastScan=scan
                counting=false
                slot,index,id=1,1,nil
            else
                s.preview,s.refs=published,refs
                refresh(s)
                return true
            end
        end
    end
end

-- Scope vanilla and Neat's container/surface discovery to this window's own updates.
local function bind(panel,name,s)
    local original=panel[name]
    if not original then return end
    local containers,surface
    local function readContainers(player)
        local list=containers(player)
        if player==s.player then addCarts(s,list) end
        if player==s.player and s.preview and not list:contains(s.preview) then list:add(s.preview) end
        return list
    end
    local function findSurface(player,...)
        if player==s.player then return s.world end
        return surface(player,...)
    end
    s.originals[name]=original
    panel[name]=function(self,...)
        containers=ISInventoryPaneContextMenu.getContainers
        surface=ISEntityUI.FindCraftSurface
        ISInventoryPaneContextMenu.getContainers=readContainers
        ISEntityUI.FindCraftSurface=findSurface
        local ok,result=pcall(original,self,...)
        ISInventoryPaneContextMenu.getContainers=containers
        ISEntityUI.FindCraftSurface=surface
        if not ok then error(result) end
        return result
    end
end

local function promote(s,item)
    local ref=s.refs[item]
    if not ref then return end
    local inv=s.player:getInventory()
    local mounted=false
    for _,id in ipairs(D.slots(s.drive)) do if id==ref.id then mounted=true break end end
    if not mounted or not ref.disk.rows[ref.key] or not inv:hasRoomFor(s.player,item) then return false end
    s.preview:getItems():remove(item)
    item:setContainer(nil)
    if not inv:AddItem(item) then
        item:setContainer(s.preview)
        s.preview:getItems():add(item)
        return false
    end
    return true
end

local function startAction(action)
    local s=action.diskSession
    if not current(s) then action:forceStop() return end
    local containers=accessible(s)
    local sources=ArrayList.new()
    for i=0,containers:size()-1 do sources:add(containers:get(i)) end
    sources:add(s.preview)
    local planner=HandcraftLogic.new(s.player,nil,s.world)
    planner:setContainers(sources)
    planner:setRecipe(action.craftRecipe)
    planner:setTargetVariableInputRatio(action.variableInputRatio)
    if action.manualInputs then
        planner:setManualSelectInputs(true)
        for index,items in pairs(action.manualInputs) do
            -- Each queued action receives candidates for the entire batch, including spent inputs.
            local available=ArrayList.new()
            for i=0,items:size()-1 do
                local item=items:get(i)
                if s.refs[item] or containers:contains(item:getContainer()) then available:add(item) end
            end
            action.manualInputs[index]=available
            planner:setManualInputsFor(action.craftRecipe:getIOForIndex(index),available)
        end
    end
    if not planner:canPerformCurrentRecipe() then action:forceStop() return end
    local inputs=planner:getRecipeData():getAllInputItems()
    local moved,required={},{}
    for i=0,inputs:size()-1 do
        local item=inputs:get(i)
        local ref=s.refs[item]
        if ref and not moved[item] then
            local row=ref.disk.rows[ref.key]
            if row then required[row]=(required[row] or 0)+1 end
            if not row or required[row]>L.available(row) or not promote(s,item) then
                for prior in pairs(moved) do
                    s.player:getInventory():Remove(prior)
                    prior:setContainer(s.preview)
                    s.preview:getItems():add(prior)
                end
                action:forceStop()
                return
            end
            moved[item]=ref
        end
    end
    for item,ref in pairs(moved) do
        L.remove(ref.disk,ref.key,1)
        s.refs[item]=nil
    end
    action.containers=containers
    action.diskStart(action)
end

local hooked
local function hookQueue()
    if hooked then return end
    hooked=true
    local normal=ISEntityUI.HandcraftStartMultiple
    ISEntityUI.HandcraftStartMultiple=function(player,logic,force,qty,add)
        local s=session
        if not s or logic~=s.panel.logic then return normal(player,logic,force,qty,add) end
        if not current(s) or not s.preview then return end
        local actions=normal(player,logic,force,qty,false)
        if actions then
            for _,action in ipairs(actions) do
                action.diskStart,action.diskSession=action.start,s
                action.start=startAction
                action.containers=accessible(s)
                if add then ISTimedActionQueue.add(action) end
            end
        end
        return actions
    end
end
Events.OnGameStart.Add(hookQueue)

local function stop()
    local s=session
    if not s then return end
    session=nil
    cjsDiskTorchPlayer(nil)
    for name,original in pairs(s.originals) do s.panel[name]=original end
    s.window:removeChild(s.loading)
    s.window.close=s.close
    if s.light then getCell():removeLamppost(s.light) end
    Events.OnTick.Remove(s.tick)
end

Events.OnGameStart.Add(function()
    lastScan=nil
    cjsDiskTorchPlayer(nil)
end)

function D.openCrafting(player,drive)
    if not D.near(player,drive) then return end
    stop()
    local world=drive:getWorldItem()
    ISEntityUI.OpenHandcraftWindow(player,world,nil,true)
    local window=ISEntityUI.GetWindowInstance(player:getPlayerNum(),"HandcraftWindow")
    if not window then return end
    local panel=window.HandCraftPanel or window.handCraftPanel
    local s={player=player,drive=drive,world=world,panel=panel,refs={},originals={},window=window,close=window.close}
    if SaucedCarts and SaucedCarts.getHeldCart then
        s.carts=player:getInventory():getAllEvalRecurse(function(item)
            return instanceof(item,"InventoryContainer") and SaucedCarts.isRegistered(item:getFullType())
        end)
    end
    local label=ISLabel:new(12,window.height-32,28,demand and "Loading disk ingredients..." or "Indexing crafting recipes...",1,1,1,1,UIFont.Small,true)
    label:initialise()
    label:setAnchorTop(false)
    label:setAnchorBottom(true)
    label.prerender=function(self)
        self:drawRect(-4,0,self.width+8,self.height,0.95,0.1,0.1,0.1)
        ISLabel.prerender(self)
    end
    window:addChild(label)
    s.loading=label
    session=s
    cjsDiskTorchPlayer(player)
    local sq=world:getSquare()
    s.light=getCell():addLamppost(sq:getX(),sq:getY(),sq:getZ(),1,0.95,0.86,6)
    if panel.updateIsoObject then
        s.originals.updateIsoObject=panel.updateIsoObject
        panel.updateIsoObject=function(self) self.logic:setIsoObject(world) end
    end
    -- Neat also replaces its container list directly when the player stops moving.
    bind(panel,"update",s)
    bind(panel,"updateContainers",s)
    panel:updateContainers(true)
    local originalClose=window.close
    window.close=function(self,...)
        if session==s then stop() end
        return originalClose(self,...)
    end
    local prepare=not demand and catalogue()
    local build
    s.tick=function()
        if not current(s) then window:close() return end
        if s.revision~=L.revision then
            s.revision=L.revision
            s.changed=true
            label:setVisible(true)
            build=nil
        end
        if prepare then
            if prepare() then prepare=nil label:setName("Loading disk ingredients...") end
        elseif not panel.logic:isCraftActionInProgress() then
            if not s.preview or s.changed then build=build or rebuild(s) end
            if build and build() then build=nil s.changed=false label:setVisible(false) end
        end
    end
    Events.OnTick.Add(s.tick)
    return window
end

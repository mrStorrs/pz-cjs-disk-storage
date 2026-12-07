require "CJSDiskDrive"
require "ISUI/ISPanel"
require "CJSDiskInventoryView"
require "ISUI/ISComboBox"
require "ISUI/ISButton"
require "ISUI/ISTextEntryBox"
local D, L = CJSDiskDrive, CJSDiskLedger
local Panel = ISPanel:derive("CJSDiskTerminal")
local active

local function button(panel,x,y,w,label,fn)
    local b = ISButton:new(x,y,w,25,label,panel,fn)
    b:initialise()
    panel:addChild(b)
end

function Panel:close()
    self:removeFromUIManager()
    if active == self then active = nil end
end

function Panel:ready()
    if D.near(self.player,self.drive) then return true end
    self:close()
    return false
end

function Panel:refresh()
    self.slot = math.max(1,math.min(self.slot,#D.slots(self.drive)))
    self.left:reload()
    self.right:reload()
    self:updateLabel()
end

function Panel:updateLabel()
    local slots = D.slots(self.drive)
    local disk = slots[self.slot] and D.disk(slots[self.slot])
    self.label = disk and string.format("Slot %d of %d     %.3f / %g weight",
        self.slot,#slots,disk.used/1000000,disk.capacity/1000000) or "Drive empty"
end

function Panel:prerender()
    ISPanel.prerender(self)
    if not self:ready() then return end
    if self.job then
        local done,message,changed=self.job()
        self.message=message
        if done then
            self.job=nil
            if changed then
                self.right:updateCount(changed.disk,changed.key)
                self.leftDirty=true
                self:updateLabel()
            else
                self:refresh()
            end
        end
    else
        if self.leftDirty then self.leftDirty=false self.left:reload() end
        if self.left.pending then self.left:step() end
        if self.right.pending then self.right:step() end
    end
    local mid=math.floor(self.width/2)
    self:drawText("Disk drive terminal",16,10,0.93,0.96,0.96,1,UIFont.Medium)
    self:drawTextRight(self.label,self.width-104,14,0.7,0.83,0.83,1,UIFont.Small)
    self:drawRect(12,42,self.width-24,1,0.7,0.34,0.47,0.48)
    self:drawRect(mid,51,1,self.height-110,0.6,0.34,0.47,0.48)
    self:drawText("Carried inventory",16,53,0.89,0.92,0.93,1,UIFont.Medium)
    self:drawText("Disk storage",mid+14,53,0.89,0.92,0.93,1,UIFont.Medium)
    self:drawText(self.message,16,self.height-29,0.75,0.87,0.86,1,UIFont.Small)
end

function Panel:cycle()
    if self.job or not self:ready() then return end
    self.slot = self.slot % math.max(1,#D.slots(self.drive)) + 1
    self:updateLabel()
end

function Panel:eject()
    if self.job or not self:ready() or not D.slots(self.drive)[self.slot] then return end
    self.message = D.eject(self.player,self.drive,self.slot) or "Disk ejected."
    self:refresh()
end

function Panel:transfer(move)
    if self.job or not self:ready() then return end
    local entry = self.right.selected
    local n = tonumber(self.quantity:getInternalText())
    if not entry or not n or n < 1 or n ~= math.floor(n) then return end
    local target = D.disk(D.slots(self.drive)[self.slot])
    if move and target == entry.disk then self.message = "Select a different target slot." return end
    if move then
        local count = L.move(entry.disk,target,entry.key,n)
        self.message = string.format("%d items transferred.",count)
        self:refresh()
    else
        local total = 0
        self.job = function()
            local wanted = math.min(16,n-total)
            local amount = D.withdraw(self.player,entry.disk,entry.key,wanted)
            total = total+amount
            return total==n or amount<wanted,string.format("%d items withdrawn.",total),entry
        end
    end
end

local orders={"lower","category","weight","count"}

local function addPane(p,x,w,isCarried)
    local view=CJSDiskInventoryView:new(x,118,w,p.height-213)
    view.panel,view.isCarried,view.order=p,isCarried,"lower"
    local search=ISTextEntryBox:new("",x,82,w-155,28)
    search:initialise()
    search:setPlaceholderText(isCarried and "Search carried items" or "Search disk storage")
    p:addChild(search)
    view.search=search
    search.onTextChange=function() view:reload() end
    local sort=ISComboBox:new(x+w-149,82,96,28,view,function(v,combo)
        v.order=orders[combo.selected]
        v:reload()
    end)
    sort:initialise()
    for _,name in ipairs({"Name","Category","Weight"}) do sort:addOption(name) end
    if not isCarried then sort:addOption("Count") end
    p:addChild(sort)
    button(p,x+w-49,83,49,"Asc",function(_,b)
        view.descending=not view.descending
        b:setTitle(view.descending and "Desc" or "Asc")
        view:reload()
    end)
    view:initialise()
    p:addChild(view)
    return view
end

function Panel:deposit()
    local p=self
    if p.job or not p:ready() or not p.left.selected then return end
    local item=p.left.selected.item
    if D.capacity[item:getFullType()] then
        p.message=D.insert(p.player,p.drive,item) or "Disk inserted."
    else
        local disk=D.disk(D.slots(p.drive)[p.slot])
        if not disk then p.message="Insert a disk first." return end
        local err,key=D.deposit(p.player,disk,item)
        p.message=err or "Item deposited."
        if key then
            p.right:updateCount(disk,key)
            p.leftDirty=true
            p:updateLabel()
        end
        return
    end
    p:refresh()
end

function D.open(player,drive)
    if not D.near(player,drive) then return end
    if active then active:close() end
    local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight()
    local w,h=math.min(1480,sw-32),math.min(980,sh-48)
    local p=Panel:new(math.floor((sw-w)/2),math.floor((sh-h)/2),w,h)
    p.player,p.drive,p.slot=player,drive,1
    p.message="Select a carried item to deposit or a stored item to withdraw."
    p:initialise()
    p.moveWithMouse=true
    p.backgroundColor={r=0.065,g=0.084,b=0.093,a=1}
    local mid=math.floor(w/2)
    p.left=addPane(p,16,mid-29,true)
    p.right=addPane(p,mid+14,w-mid-30,false)
    local y=h-83
    button(p,16,y,112,"Deposit / insert",Panel.deposit)
    button(p,134,y,76,"Next slot",Panel.cycle)
    button(p,216,y,64,"Eject",Panel.eject)
    p.quantity=ISTextEntryBox:new("1",mid+14,y,52,25)
    p.quantity:initialise()
    p:addChild(p.quantity)
    p.quantity:setOnlyNumbers(true)
    button(p,mid+72,y,90,"Withdraw",function(s) s:transfer(false) end)
    button(p,mid+168,y,105,"Move to slot",function(s) s:transfer(true) end)
    button(p,16,y+28,90,"Recipes",function(s)
        if s:ready() then ISEntityUI.OpenHandcraftWindow(s.player,nil,"*",false) end
    end)
    button(p,112,y+28,110,"Stage recipe",function(s)
        if not s.job and s:ready() then
            local job,err=D.craftJob(s.player,s.drive)
            s.job,s.message=job,err or "Finding recipe ingredients..."
        end
    end)
    button(p,w-84,9,68,"Close",Panel.close)
    active = p
    p:addToUIManager()
    p:refresh()
    return p
end

Events.OnFillWorldObjectContextMenu.Add(function(index,menu,objects,test)
    if test or isClient() then return end
    local player = getSpecificPlayer(index)
    local seen = {}
    for _,object in ipairs(objects) do
        local square = object:getSquare()
        if square and not seen[square] then
            seen[square] = true
            local ground = square:getWorldObjects()
            for i=0,ground:size()-1 do
                local item = ground:get(i):getItem()
                if item:getFullType() == D.type then
                    menu:addOption("Open disk drive",player,D.open,item)
                end
            end
        end
    end
end)

Events.OnFillInventoryObjectContextMenu.Add(function(index,menu,selection)
    local p = active
    if not p or p.job or not p:ready() or p.player ~= getSpecificPlayer(index) then return end
    local first = selection[1]
    if not instanceof(first,"InventoryItem") then first = first and first.items[2] end
    if not first or first:getOutermostContainer() ~= p.player:getInventory() then return end
    if D.capacity[first:getFullType()] then
        menu:addOption("Insert disk",p,function(s)
            if s.job or not s:ready() then return end
            s.message = D.insert(s.player,s.drive,first) or "Disk inserted."
            s:refresh()
        end)
    elseif D.slots(p.drive)[p.slot] then
        menu:addOption("Deposit selected into slot "..p.slot,p,function(s)
            if s.job or not s:ready() then return end
            local disk = D.disk(D.slots(s.drive)[s.slot])
            if not disk then return end
            local outer,inner,total = 1,2,0
            local seen = {}
            s.job = function()
                for i=1,16 do
                    local group = selection[outer]
                    if not group then return true,string.format("%d items deposited.",total) end
                    local item
                    if instanceof(group,"InventoryItem") then
                        item,outer = group,outer+1
                    else
                        item = group.items[inner]
                        inner = inner+1
                        if not item then outer,inner = outer+1,2 end
                    end
                    if item and not seen[item] then
                        seen[item] = true
                        local err = D.deposit(s.player,disk,item)
                        if err then return true,err end
                        total = total+1
                    end
                end
                return false,string.format("%d items deposited.",total)
            end
            s:refresh()
        end)
    end
end)

Events.OnContainerUpdate.Add(function()
    if active then active.leftDirty=true end
end)

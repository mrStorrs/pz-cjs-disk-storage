require "CJSDiskDrive"
require "ISUI/ISPanel"
require "ISUI/ISScrollingListBox"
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
    self.list:clear()
    local slots = D.slots(self.drive)
    self.slot = math.max(1,math.min(self.slot,#slots))
    self.filter = string.lower(self.search:getInternalText())
    self.scanSlot,self.scanIndex,self.scanning = 1,1,true
    self:updateLabel()
end

function Panel:updateLabel()
    local slots = D.slots(self.drive)
    local disk = slots[self.slot] and D.disk(slots[self.slot])
    self.label = disk and string.format("Slot %d of %d     %.3f / %g weight",
        self.slot,#slots,disk.used/1000000,disk.capacity/1000000) or "Drive empty"
end

function Panel:scan()
    local slots = D.slots(self.drive)
    for step=1,96 do
        local id = slots[self.scanSlot]
        if not id then self.scanning = false return end
        local disk = D.disk(id)
        local key = disk.keys[self.scanIndex]
        local row = key and disk.rows[key]
        self.scanIndex = self.scanIndex+1
        if not key then
            self.scanIndex = 1
            self.scanSlot = self.scanSlot + 1
        elseif self.filter == "" or string.find(string.lower(row.name),self.filter,1,true) then
            self.list:addItem(string.format("[%d] %s  x%d",self.scanSlot,row.name,row.count),
                {key=key,disk=disk,index=self.scanSlot})
            if #self.list.items == 96 then self.scanning = false return end
        end
    end
end

function Panel:prerender()
    ISPanel.prerender(self)
    if not self:ready() then return end
    if self.job then
        local done,message = self.job()
        self.message = message
        if done then self.job = nil self:refresh() end
    elseif self.scanning then self:scan() end
    self:drawText(self.label,12,9,1,1,1,1,UIFont.Small)
    self:drawText("Search",12,28,0.8,0.85,0.88,1,UIFont.Small)
    self:drawText("Quantity",260,28,0.8,0.85,0.88,1,UIFont.Small)
    self:drawText(self.message,12,365,0.7,0.9,1,1,UIFont.Small)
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
    local selected = self.list.items[self.list.selected]
    local n = tonumber(self.quantity:getInternalText())
    if not selected or not n or n < 1 or n ~= math.floor(n) then return end
    local entry = selected.item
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
            return total==n or amount<wanted,string.format("%d items withdrawn.",total)
        end
    end
end

function D.open(player,drive)
    if not D.near(player,drive) then return end
    if active then active:close() end
    local p = Panel:new(50,90,520,400)
    p.player,p.drive,p.slot = player,drive,1
    p.message = "Right-click carried items to insert a disk or deposit items."
    p:initialise()
    p.moveWithMouse = true
    p.backgroundColor.a = 0.96
    p.search = ISTextEntryBox:new("",12,47,240,25)
    p.search:initialise()
    p:addChild(p.search)
    p.search.onTextChange = function() p:refresh() end
    p.quantity = ISTextEntryBox:new("1",260,47,70,25)
    p.quantity:initialise()
    p:addChild(p.quantity)
    p.quantity:setOnlyNumbers(true)
    p.list = ISScrollingListBox:new(12,78,496,212)
    p.list:initialise()
    p:addChild(p.list)
    button(p,340,40,85,"Next slot",Panel.cycle)
    button(p,430,40,78,"Eject",Panel.eject)
    button(p,12,300,104,"Withdraw",function(s) s:transfer(false) end)
    button(p,120,300,124,"Move to slot",function(s) s:transfer(true) end)
    button(p,248,300,120,"Recipes",function(s)
        if s:ready() then ISEntityUI.OpenHandcraftWindow(s.player,nil,"*",false) end
    end)
    button(p,372,300,132,"Stage recipe",function(s)
        if not s.job and s:ready() then
            local job,err = D.craftJob(s.player,s.drive)
            s.job,s.message = job,err or "Finding recipe ingredients..."
        end
    end)
    button(p,12,331,104,"Next page",function(s)
        if not s.scanning and D.slots(s.drive)[s.scanSlot] then
            s.list:clear()
            s.scanning = true
        end
    end)
    button(p,120,331,124,"First page",Panel.refresh)
    button(p,435,6,72,"Close",Panel.close)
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

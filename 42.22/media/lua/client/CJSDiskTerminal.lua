require "CJSDiskDrive"
require "ISUI/ISPanel"
require "ISUI/ISResizeWidget"
require "CJSDiskInventoryView"
require "ISUI/ISContextMenu"
require "neatui_framework/ui/ni_squarebutton"
require "ISUI/ISTextEntryBox"
require "neatui_framework/neattool/neattool_3patch"
local D, L = CJSDiskDrive, CJSDiskLedger
local Panel = ISPanel:derive("CJSDiskTerminal")
local active

local TextButton=NI_SquareButton:derive("CJSDiskTextButton")

function TextButton:render()
    local shade=self.pressed and 0.35 or self:isMouseOver() and 0.65 or 0.48
    local p=self.target
    if not NeatTool.ThreePatch.drawHorizontal(self,0,0,self.width,self.height,p.capLeft,p.capMiddle,p.capRight,1,shade,shade,shade) then
        NI_SquareButton.render(self)
    end
    self:drawTextCentre(self.title,self.width/2,(self.height-getTextManager():getFontHeight(UIFont.Small))/2,0.95,0.97,0.96,1,UIFont.Small)
end

local SlotButton=NI_SquareButton:derive("CJSDiskSlotButton")
local slotColors={{0.16,0.54,0.31},{0.84,0.42,0.08},{0.72,0.19,0.19}}

function SlotButton:render()
    NI_SquareButton.render(self)
    if self.selected and self.buttonBorderTexture then
        self:drawTextureScaled(self.buttonBorderTexture,0,0,self.width,self.height,1,0.44,0.88,1)
    end
    if self.showUsage then
        self:drawText(self.usage,self.width+3,(self.height-self.fontHeight)/2,0.9,0.9,0.9,1,UIFont.Small)
    end
end

local function widthFor(label)
    return getTextManager():MeasureStringX(UIFont.Small,label)+24
end

local function button(panel,x,y,w,label,fn)
    local b=TextButton:new(x,y,panel.controlH,nil,panel,fn)
    b:initialise()
    b:setWidth(w)
    b:setTitle(label)
    panel:addChild(b)
    return b
end

function Panel:close()
    self:removeFromUIManager()
    if active == self then active = nil end
end

function Panel:ready()
    if active~=self then return false end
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
    self.slotRevision=L.revision
    local disk
    for index,b in ipairs(self.slotButtons) do
        local mounted=slots[index] and D.disk(slots[index])
        b.selected=mounted~=nil and index==self.slot
        b:setActive(mounted~=nil)
        b.enable=mounted~=nil
        local capacity=mounted and mounted.capacity
        if capacity~=b.capacity then
            b.capacity=capacity
            b.diskIcon=capacity and getTexture(string.format("media/textures/Item_CJSDSDisk%d.png",capacity/1000000)) or nil
        end
        b:setIcon(b.diskIcon)
        local percent=mounted and math.floor(100*mounted.used/capacity)
        if percent~=b.percent or not b.usage then
            b.percent=percent
            b.usage=percent and (percent.."%") or "-"
            b.tooltip=percent and ("Slot "..index.."  "..b.usage.." full") or ("Slot "..index.."  Empty")
            if percent then
                local color=slotColors[percent>=95 and 3 or percent>=75 and 2 or 1]
                b:setActiveColor(color[1],color[2],color[3])
            end
        end
        if b.selected then disk=mounted end
    end
    self.label = disk and string.format("Slot %d of %d     %.3f / %g weight",
        self.slot,#slots,disk.used/1000000,disk.capacity/1000000) or "Drive empty"
end

function Panel:prerender()
    ISPanel.prerender(self)
    if not self:ready() then return end
    if self.layoutPending and not self.grip.resizing then
        self.layoutPending=false
        self:layout()
    end
    if self.slotRevision~=L.revision then self:updateLabel() end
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
    if self.titleSkin then
        self.titleSkin:render(self:getAbsoluteX(),self:getAbsoluteY(),self.width,self.titleHeight,0.08,0.08,0.08,0.84)
    else
        self:drawRect(0,0,self.width,self.titleHeight,0.84,0.08,0.08,0.08)
    end
    self:drawText(self.titleText,12,8,0.93,0.96,0.96,1,UIFont.Medium)
    self:drawTextRight(self.label,self.labelRight,self.labelY,0.85,0.85,0.85,1,UIFont.Small)
    self:drawRect(12,self.headingY-10,self.width-24,1,0.7,0.36,0.36,0.36)
    self:drawRect(mid,self.headingY,1,self.footerY-self.headingY-12,0.6,0.34,0.47,0.48)
    self:drawText("Disk storage",mid+14,self.headingY,0.89,0.92,0.93,1,UIFont.Medium)
    self:drawText(self.message,16,self.height-getTextManager():getFontHeight(UIFont.Small)-9,0.75,0.87,0.86,1,UIFont.Small)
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

function Panel:moveSelection(view,version)
    if version and version~=view.selectionVersion then return end
    if self.job or not self:ready() or not view.selection then return end
    local rows,set=view.results,view.selection
    local slot=self.slot
    local slots=D.slots(self.drive)
    local target=view.isCarried and slots[slot] and D.disk(slots[slot])
    if view.isCarried and not target then self.message="Insert a destination disk first." return end
    local rangeIndex=set.first
    local iterate,state,override=pairs(set.overrides)
    local row,memberIndex,moved,total,skipped=nil,1,0,0,0
    self.job=function()
        local slots=D.slots(self.drive)
        if target and D.disk(slots[slot])~=target then return true,"Destination disk removed." end
        local budget=16
        local done=false
        while budget>0 do
            if not row then
                local index
                if rangeIndex<=set.last then
                    index=rangeIndex
                    rangeIndex=rangeIndex+1
                    if set.overrides[index]==false then index=nil end
                else
                    local marked
                    override,marked=iterate(state,override)
                    if not override then done=true break end
                    if marked and (override<set.first or override>set.last) then index=override end
                end
                row=index and rows[index]
                memberIndex,moved=1,0
                budget=budget-1
            elseif not row.members[memberIndex] then
                row=nil
                budget=budget-1
            elseif view.isCarried then
                local item=row.members[memberIndex]
                if (self.bag and item:getContainer()~=self.bag:getInventory()) or D.deposit(self.player,target,item,slots,slot) then skipped=skipped+1 else total=total+1 end
                memberIndex=memberIndex+1
                budget=budget-1
            else
                local member=row.members[memberIndex]
                if D.disk(slots[member.index])~=member.disk then return true,"Source disk removed." end
                local wanted=math.min(member.count-moved,budget)
                local amount=D.withdraw(self.player,member.disk,member.key,wanted,self.bag)
                total,moved=total+amount,moved+amount
                budget=budget-math.max(1,amount)
                if amount<wanted then skipped=skipped+member.count-moved end
                if amount<wanted or moved==member.count then memberIndex,moved=memberIndex+1,0 end
            end
        end
        local message=string.format("%d selected items %s.",total,view.isCarried and "deposited" or "withdrawn")
        if done and skipped>0 then message=message..string.format(" %d skipped.",skipped) end
        return done,message
    end
end

function Panel:withdraw(quantity,source)
    if self.job or not self:ready() then return end
    if not source and self.right.selection then return self:moveSelection(self.right) end
    local entry = source or self.right.selected
    local n = quantity or tonumber(self.quantity:getInternalText())
    if not entry or not n or n < 1 or n ~= math.floor(n) then return end
    if self.right.groups[entry.kind]==nil or self.right.groups[entry.kind][entry.name]~=entry then return end
    local index,total=1,0
    local touched,multiple
    local function batch()
        local budget=16
        while budget>0 and total<n and index<=#entry.members do
            local part=entry.members[index]
            local slots=D.slots(self.drive)
            if D.disk(slots[part.index])~=part.disk then return true,"Source disk removed." end
            local row=part.disk.rows[part.key]
            if not row then
                index=index+1
                budget=budget-1
            else
                local wanted=math.min(n-total,row.count,budget)
                local amount=D.withdraw(self.player,part.disk,part.key,wanted,self.bag)
                total=total+amount
                budget=budget-math.max(1,amount)
                if amount>0 then
                    if touched and touched~=part then multiple=true end
                    touched=part
                end
                if amount<wanted or not part.disk.rows[part.key] then index=index+1 end
            end
        end
        local done=total>=n or index>#entry.members
        local changed=not multiple and touched or nil
        return done,string.format("%d items withdrawn.",total),changed
    end
    self.job=batch
end

local function dismissTransfer(panel)
    if panel.transferMenu then
        panel:removeChild(panel.transferMenu)
        panel.transferMenu=nil
    end
end

function Panel:openTransfer()
    if self.job or not self:ready() then return end
    dismissTransfer(self)
    local slots=D.slots(self.drive)
    if #slots<2 then self.message="Insert two disks to transfer items." return end

    local h=self.controlH
    local w=math.min(self.width-24,math.max(400,widthFor("Destination")*2+96))
    local height=h*4+32
    local menu=ISPanel:new(math.floor((self.width-w)/2),math.floor((self.height-height)/2),w,height)
    menu:initialise()
    menu.backgroundColor={r=0.10,g=0.10,b=0.10,a=0.98}
    menu.controlH,menu.capLeft,menu.capMiddle,menu.capRight=h,self.capLeft,self.capMiddle,self.capRight
    self:addChild(menu)
    self.transferMenu=menu
    local half=math.floor((w-76)/2)
    local choices={}
    local function choose(ctrl,index,id)
        if self.transferMenu~=menu then return end
        ctrl.index,ctrl.diskId=index,id
        ctrl:setTitle("Slot "..index)
        menu.confirm.enable=choices[1].diskId~=choices[2].diskId
    end
    local function pick(_,ctrl)
        local list=ISContextMenu.get(self.player:getPlayerNum(),ctrl:getAbsoluteX(),ctrl:getAbsoluteY()+ctrl.height)
        for index,id in ipairs(D.slots(self.drive)) do
            list:addOption("Slot "..index,ctrl,choose,index,id)
        end
    end
    choices[1]=button(menu,12,h*2+6,half,"",pick)
    choices[2]=button(menu,w-12-half,h*2+6,half,"",pick)
    menu.source,menu.destination=choices[1],choices[2]
    menu.render=function(m)
        m:drawText("Transfer disk contents",12,8,1,1,1,1,UIFont.Medium)
        m:drawText("Source",12,h+8,1,1,1,1,UIFont.Small)
        m:drawText("Destination",w-12-half,h+8,1,1,1,1,UIFont.Small)
        local x,y=math.floor(w/2),math.floor(2.5*h+6)
        m:drawRect(x-13,y-1,24,3,1,1,1,1)
        for step=0,6 do m:drawRect(x+6+step,y-6+step,2,14-2*step,1,1,1,1) end
    end
    menu.confirm=button(menu,w-12-widthFor("Transfer"),height-h-12,widthFor("Transfer"),"Transfer",function()
        if self.transferMenu~=menu or not self:ready() or self.job then return end
        local left,right=menu.source,menu.destination
        local function mounted()
            local current=D.slots(self.drive)
            return current[left.index]==left.diskId and current[right.index]==right.diskId
        end
        if not mounted() or left.diskId==right.diskId then
            self.message="Choose two different mounted disks."
            return
        end
        local source,target=D.disk(left.diskId),D.disk(right.diskId)
        if not source or not target then return end
        dismissTransfer(self)
        local index,total,revision=source.size,0,source.revision
        self.job=function()
            if not mounted() or revision~=source.revision then
                return true,string.format("Transfer stopped after %d items. Disk storage changed.",total)
            end
            -- Removing a row swaps in the last row. Walking backwards visits each original row once.
            for i=1,16 do
                if index==0 then break end
                local key=source.keys[index]
                local current=D.slots(self.drive)
                for offset=0,#current-1 do
                    local destination=D.disk(current[(right.index-1+offset)%#current+1])
                    if destination and destination~=source then
                        total=total+L.move(source,destination,key,source.rows[key].count)
                        if not source.rows[key] then break end
                    end
                end
                index=index-1
            end
            revision=source.revision
            local message=string.format("%d items transferred from slot %d.",total,left.index)
            if index==0 and source.size>0 then message=message.." Remaining items did not fit." end
            return index==0,message
        end
    end)
    menu.cancel=button(menu,12,height-h-12,widthFor("Cancel"),"Cancel",function() dismissTransfer(self) end)
    choose(menu.source,self.slot,slots[self.slot])
    local dest=self.slot==1 and 2 or 1
    choose(menu.destination,dest,slots[dest])
end

local orders={"lower","category","weight","count"}
local sortNames={"Name","Category","Weight","Count"}

local function addPane(p,x,w,isCarried,existing)
    local view=existing or CJSDiskInventoryView:new(x,p.listY,w,p.footerY-p.listY-12)
    view.panel,view.isCarried,view.order=p,isCarried,view.order or "lower"
    if existing then
        view:setX(x) view:setY(p.listY)
        view:setWidth(w) view:setHeight(p.footerY-p.listY-12)
        view:setConfig(view.itemHeight,view.padding)
        view:setDataSource(view.dataSource,true)
    end
    local compact=w<widthFor("Search inventory")+widthFor("Category")+widthFor("Desc")+40
    local directionW=compact and 0 or widthFor("Desc")
    local sortW=widthFor("Category")+16
    local search=ISTextEntryBox:new(existing and existing.search:getInternalText() or "",x,p.searchY,w-sortW-directionW-16,p.controlH)
    search:initialise()
    search:setPlaceholderText(isCarried and "Search carried items" or "Search disk storage")
    p:addChild(search)
    view.search=search
    search.onTextChange=function() view:reload() end
    local function setOrder(b,index)
        view.order=orders[index]
        b:setTitle(sortNames[index])
        view:reload()
    end
    local sortTitle="Name"
    for i,order in ipairs(orders) do if view.order==order then sortTitle=sortNames[i] end end
    button(p,x+w-directionW-sortW-8,p.searchY,sortW,sortTitle,function(_,b)
        local menu=ISContextMenu.get(p.player:getPlayerNum(),b:getAbsoluteX(),b:getAbsoluteY()+b.height)
        for index,name in ipairs(sortNames) do
            if not isCarried or index<4 then menu:addOption(name,b,setOrder,index) end
        end
        if compact then menu:addOption(view.descending and "Sort ascending" or "Sort descending",view,function(v) v.descending=not v.descending v:reload() end) end
    end)
    if not compact then button(p,x+w-directionW,p.searchY,directionW,view.descending and "Desc" or "Asc",function(_,b)
        view.descending=not view.descending
        b:setTitle(view.descending and "Desc" or "Asc")
        view:reload()
    end)
    end
    if not existing then view:initialise() end
    p:addChild(view)
    return view
end

function Panel:deposit(all,entry)
    if not entry and self.left.selection then return self:moveSelection(self.left) end
    entry=entry or self.left.selected
    if self.job or not self:ready() or not entry then return end
    if all and self.left.read then self.message="Still counting carried items." return end
    local slot=self.slot
    local disk=D.disk(D.slots(self.drive)[slot])
    local inserting=D.capacity[entry.kind]
    if not inserting and not disk then self.message="Insert a disk first." return end
    local index,total,lastError,lastKey,lastDisk=1,0,nil
    local function batch()
        if not inserting and D.disk(D.slots(self.drive)[slot])~=disk then return true,"Destination disk removed." end
        for i=1,16 do
            local item=entry.members[index]
            if not item then break end
            index=index+1
            local err
            if self.bag and item:getContainer()~=self.bag:getInventory() then err="Item moved."
            elseif inserting then err=D.insert(self.player,self.drive,item)
            else err,lastKey,lastDisk=D.deposit(self.player,disk,item,D.slots(self.drive),slot) end
            if err then lastError=err else total=total+1 end
            if total>0 and not all then break end
            if inserting and #D.slots(self.drive)>=8 then break end
        end
        local done=index>#entry.members or (total>0 and not all) or (inserting and #D.slots(self.drive)>=8)
        return done,string.format("%d %s.",total,inserting and "inserted" or "deposited")..(lastError and (" "..lastError) or "")
    end
    local done,message=batch()
    self.message=message
    if not done then self.job=batch
    elseif total==1 and lastKey and not all then
        self.right:updateCount(lastDisk,lastKey)
        self.left:reload()
        self:updateLabel()
    else self:refresh() end
end

function Panel:depositAll()
    if self.job or not self:ready() then return end
    local slot=self.slot
    local id=D.slots(self.drive)[slot]
    local disk=id and D.disk(id)
    if not disk then self.message="Insert a destination disk first." return end
    local read=D.carriedItems(self.player,self.bag)
    local total,noRoom=0,0
    self.job=function()
        if D.slots(self.drive)[slot]~=id then return true,"Transfer stopped: destination disk removed." end
        local done
        for i=1,16 do
            local item,_,finished=read()
            if finished then done=true break end
            if item then
                local err=D.deposit(self.player,disk,item,D.slots(self.drive),slot)
                if not err then total=total+1
                elseif err==D.fullMessage then noRoom=noRoom+1 end
            end
        end
        local message=string.format("%d carried items deposited.",total)
        if done and noRoom>0 then message=message..string.format(" %d did not fit.",noRoom) end
        return done,message
    end
end

local function bagTitle(panel)
    return "Inventory: "..(panel.bag and panel.bag:getDisplayName() or "All").."  v"
end

local function selectBag(panel,bag)
    if panel.job or not panel:ready() or not D.ownsBag(panel.player,bag) then return end
    panel.bag=bag
    panel.bagButton:setTitle(bagTitle(panel))
    panel.left:reload()
end

local function chooseBag(panel,b)
    if panel.job then return end
    local menu=ISContextMenu.get(panel.player:getPlayerNum(),b:getAbsoluteX(),b:getAbsoluteY()+b.height)
    menu:addOption("All",panel,selectBag,nil)
    local bags=panel.player:getInventory():getAllEvalRecurse(function(item)
        return instanceof(item,"InventoryContainer") and not D.hidden(item:getFullType())
    end)
    for i=0,bags:size()-1 do
        local bag=bags:get(i)
        menu:addOption(bag:getDisplayName(),panel,selectBag,bag)
    end
end

local function layout(p)
    local w,h,player=p.width,p.height,p.player
    local quantity=p.quantity and p.quantity:getInternalText() or "1"
    dismissTransfer(p)
    p:clearChildren()
    local tm=getTextManager()
    local small,medium=tm:getFontHeight(UIFont.Small),tm:getFontHeight(UIFont.Medium)
    p.controlH=math.max(32,small+12)
    local size=math.max(22,math.min(32,small+4))
    local gap=3
    local closeWidth=widthFor("Close")
    p.titleText="Disk drive terminal"
    local function slotStart() return 22+tm:MeasureStringX(UIFont.Medium,p.titleText) end
    local right=w-closeWidth-24
    if slotStart()+8*(size+gap)>right then p.titleText="Disk drive" end
    if slotStart()+8*(size+gap)>right then p.titleText="" end
    local start=slotStart()
    size=math.min(size,math.floor((right-start)/8)-gap)
    local percentWidth=tm:MeasureStringX(UIFont.Small,"100%")+6
    local showUsage=start+8*(size+gap+percentWidth)<=right
    local pitch=size+gap+(showUsage and percentWidth or 0)
    local usedWidth=tm:MeasureStringX(UIFont.Small,"Slot 8 of 8     65536.000 / 65536 weight")
    p.titleHeight=math.max(size,medium,p.controlH)+12
    p.labelRight,p.labelY=right,8
    p.headingY=p.titleHeight+8
    if start+8*pitch+usedWidth+8>right then
        p.labelRight,p.labelY=w-16,p.titleHeight+2
        p.headingY=p.headingY+small+4
    end
    p.slotButtons={}
    local function selectSlot(panel,b)
        if panel.job or not panel:ready() or not D.slots(panel.drive)[b.index] then return end
        panel.slot=b.index
        panel:updateLabel()
    end
    for i=1,8 do
        local b=SlotButton:new(start+(i-1)*pitch,math.floor((p.titleHeight-size)/2),size,nil,p,selectSlot)
        b:initialise()
        b.index,b.fontHeight,b.showUsage=i,small,showUsage
        p:addChild(b)
        p.slotButtons[i]=b
    end
    p:updateLabel()
    p.bagButton=button(p,16,p.headingY,math.floor(w/2)-30,bagTitle(p),chooseBag)
    p.searchY=p.headingY+math.max(medium,p.controlH)+10
    p.listY=p.searchY+p.controlH+12
    local gap=8
    local x,line=16,0
    local function place(width)
        if x+width>w-16 then x,line=16,line+1 end
        local pos=x
        x=x+width+gap
        return pos,line
    end
    local actions={
        {"Deposit / insert",function(s) s:deposit(false) end},{"Transfer all",Panel.depositAll},
        {"Next slot",Panel.cycle},{"Eject",Panel.eject},{"Quantity"},
        {"Withdraw",function(s) s:withdraw() end},{"Transfer",Panel.openTransfer},
        {"Crafting",function(s)
            if s:ready() and not s.job then D.openCrafting(s.player,s.drive) end
        end}
    }
    for _,action in ipairs(actions) do
        action.width=widthFor(action[1])
        action.x,action.line=place(action.width)
    end
    if line>0 and h-small-22-(line+1)*(p.controlH+gap)-p.listY<4*(small+16) then
        local full=actions
        actions={{"Actions",function(_,b)
            local menu=ISContextMenu.get(player:getPlayerNum(),b:getAbsoluteX(),b:getAbsoluteY())
            for _,action in ipairs(full) do
                if action[2] and action[2]~=Panel.openTransfer and action[2]~=Panel.depositAll then menu:addOption(action[1],p,action[2]) end
            end
        end}, {"Transfer all",Panel.depositAll},{"Quantity"},{"Withdraw",function(s) s:withdraw() end},{"Transfer",Panel.openTransfer}}
        x,line=16,0
        for _,action in ipairs(actions) do
            action.width=widthFor(action[1])
            action.x,action.line=place(action.width)
        end
    end
    p.footerY=h-small-22-(line+1)*(p.controlH+gap)
    local mid=math.floor(w/2)
    p.left=addPane(p,16,mid-29,true,p.left)
    p.right=addPane(p,mid+14,w-mid-30,false,p.right)
    for _,action in ipairs(actions) do
        local y=p.footerY+action.line*(p.controlH+gap)
        if action[2] then button(p,action.x,y,action.width,action[1],action[2])
        else
            p.quantity=ISTextEntryBox:new(quantity,action.x,y,action.width,p.controlH)
            p.quantity:initialise()
            p:addChild(p.quantity)
            p.quantity:setOnlyNumbers(true)
        end
    end
    button(p,w-closeWidth-16,9,closeWidth,"Close",Panel.close)
    local grip=ISResizeWidget:new(w-24,h-24,24,24,p,false)
    grip:initialise()
    grip.icon=getTexture("media/ui/NeatUI/Resize/ResizeIcon.png")
    grip.render=function(g) g:drawTextureScaled(g.icon,2,2,20,20,0.85,1,1,1) end
    grip.resizeFunction=function(panel,width,height)
        panel:setWidth(math.min(width,getCore():getScreenWidth()-math.max(0,panel:getX())))
        panel:setHeight(height)
        panel.layoutPending=true
    end
    p:addChild(grip)
    p.grip=grip
end

function D.open(player,drive)
    if not D.near(player,drive) then return end
    if active then active:close() end
    local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight()
    local w,h=sw-32,sh-48
    local p=Panel:new(math.floor((sw-w)/2),math.floor((sh-h)/2),w,h)
    -- Viewpoint inspects each visible popup through raw Lua table fields.
    p.Type=Panel.Type
    p.player,p.drive,p.slot=player,drive,1
    p.message="Ctrl-click to toggle rows. Shift-click to select a range."
    p:initialise()
    p.moveWithMouse=true
    p.backgroundColor={r=0.08,g=0.08,b=0.08,a=0.80}
    p.titleSkin=NinePatchTexture.getSharedTexture("media/ui/NeatUI/DefaultPanel/MainTitle_BG.png")
    p.capLeft=getTexture("media/ui/NeatUI/Button/Button_FULL_L.png")
    p.capMiddle=getTexture("media/ui/NeatUI/Button/Button_FULL_M.png")
    p.capRight=getTexture("media/ui/NeatUI/Button/Button_FULL_R.png")
    p.minimumWidth=math.min(w,560)
    p.minimumHeight=math.min(h,410)
    p.layout=layout
    layout(p)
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
            local slot=s.slot
            local disk = D.disk(D.slots(s.drive)[slot])
            if not disk then return end
            local outer,inner,total,noRoom = 1,2,0,0
            local seen = {}
            s.job = function()
                for i=1,16 do
                    if D.disk(D.slots(s.drive)[slot])~=disk then return true,"Destination disk removed." end
                    local group = selection[outer]
                    if not group then
                        local message=string.format("%d items deposited.",total)
                        if noRoom>0 then message=message..string.format(" %d did not fit.",noRoom) end
                        return true,message
                    end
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
                        local err = D.deposit(s.player,disk,item,D.slots(s.drive),slot)
                        if err==D.fullMessage then noRoom=noRoom+1
                        elseif err then return true,err
                        else total=total+1 end
                    end
                end
                return false,string.format("%d items deposited.",total)
            end
            s:refresh()
        end)
    end
end)

local function refreshCarried()
    if active then active.leftDirty=true end
end

Events.OnContainerUpdate.Add(refreshCarried)
Events.OnClothingUpdated.Add(refreshCarried)

Events.OnGameBoot.Add(function()
    if ViewpointLoot then
        local use=ViewpointLoot.use
        ViewpointLoot.use=function(player,item,action)
            if action=="ContextMenu_CJSDiskOpen" then
                if not isClient() and item:getFullType()==D.type then return D.open(player,item) end
                return
            end
            return use(player,item,action)
        end
    end
    local onFavorite=ISInventoryPaneContextMenu.onFavorite
    ISInventoryPaneContextMenu.onFavorite=function(...)
        refreshCarried()
        return onFavorite(...)
    end
end)

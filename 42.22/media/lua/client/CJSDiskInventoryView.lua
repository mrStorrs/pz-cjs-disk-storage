require "neatui_framework/scrollview/niscrollbar"
require "neatui_framework/scrollview/nivirtualscrollview"
require "ISUI/ISPanel"

local View = NIVirtualScrollView:derive("CJSDiskInventoryView")
CJSDiskInventoryView = View
local Row = ISPanel:derive("CJSDiskInventoryRow")
local D = CJSDiskDrive
local scripts = {}

local function metadata(kind)
    local data = scripts[kind]
    if not data then
        local script = getScriptManager():FindItem(kind)
        local category = script and script:getDisplayCategory()
        data = {category=category and (getTextOrNull("IGUI_ItemCat_"..category) or category) or "",
                texture=script and script:getNormalTexture()}
        scripts[kind] = data
    end
    return data
end

local function clipped(text,width)
    local tm = getTextManager()
    if tm:MeasureStringX(UIFont.Small,text)<=width then return text end
    return tm:WrapText(UIFont.Small,text,math.max(1,width),1,"...")
end

function Row:render()
    local e = self.entry
    if not e then return end
    local w = self.width
    if self.view:isMarked(e) then self:drawRect(0,0,w,self.height,0.85,0.30,0.30,0.30)
    elseif self:isMouseOver() then self:drawRect(0,0,w,self.height,0.65,0.22,0.22,0.22) end
    if e.texture then self:drawTextureScaledAspect(e.texture,5,5,27,27,1,1,1,1) end
    local y=math.floor((self.height-self.view.fontHeight)/2)
    self:drawText(self.title,42,y,0.94,0.95,0.94,1,UIFont.Small)
    self:drawTextRight(e.amount,w-8,y,0.82,0.91,0.88,1,UIFont.Small)
end

function View:isMarked(entry)
    local set=self.selection
    if not set then return self.selected==entry end
    local i=entry.position
    if not i then return false end
    if set.overrides[i]~=nil then return set.overrides[i] end
    return i>=set.first and i<=set.last
end

function View:selectRow(entry,shift,ctrl)
    if self.panel.job then return end
    if (shift or ctrl) and not entry.position then
        self.panel.message="Wait for the sorted rows to appear."
        return
    end
    local anchor=self.anchor or entry
    if shift and anchor.position then
        self.selection={first=math.min(anchor.position,entry.position),last=math.max(anchor.position,entry.position),overrides={}}
    elseif ctrl then
        local marked=self:isMarked(entry)
        local i=self.selected and self.selected.position
        self.selection=self.selection or {first=i or 1,last=i or 0,overrides={}}
        self.selection.overrides[entry.position]=not marked
    else
        self.selection=nil
    end
    self.selectionVersion=(self.selectionVersion or 0)+1
    self.anchor=shift and anchor or entry
    self.selected=entry
end

function Row:onMouseDown()
    self.view:selectRow(self.entry,isShiftKeyDown(),isCtrlKeyDown())
    return true
end

function Row:onRightMouseUp()
    local v,e=self.view,self.entry
    if v.panel.job then return true end
    if not v:isMarked(e) then v:selectRow(e,false,false) end
    local menu=ISContextMenu.get(v.panel.player:getPlayerNum(),getMouseX(),getMouseY())
    if v.selection then
        menu:addOption(v.isCarried and "Deposit selected stacks" or "Withdraw selected stacks",v.panel,v.panel.moveSelection,v,v.selectionVersion)
        return true
    end
    if v.isCarried then
        local verb=D.capacity[e.kind] and "Insert" or "Deposit"
        menu:addOption(verb.." 1",v.panel,v.panel.deposit,false,e)
        menu:addOption(verb.." all ("..e.count..")",v.panel,v.panel.deposit,true,e)
    else
        menu:addOption("Withdraw 1",v.panel,v.panel.withdraw,1,e)
        menu:addOption("Withdraw all ("..e.count..")",v.panel,v.panel.withdraw,e.count,e).notAvailable = v.read~=nil
    end
    return true
end

function Row:onMouseDoubleClick()
    if isShiftKeyDown() or isCtrlKeyDown() or self.view.panel.job then return true end
    self.view:selectRow(self.entry,false,false)
    if self.view.isCarried then self.view.panel:deposit() else self.view.panel:withdraw() end
    return true
end

function View:createChildren()
    self.fontHeight=getTextManager():getFontHeight(UIFont.Small)
    self.itemHeight,self.padding = math.max(36,self.fontHeight+14),3
    self.onCreateItem = function()
        local row = Row:new(0,0,self.width-20,self.itemHeight)
        row.view,row.background,row.border = self,false,false
        return row
    end
    self.onUpdateItem = function(row,e)
        row.entry = e
        row.title = clipped(e.name,row.width-54-getTextManager():MeasureStringX(UIFont.Small,e.amount))
    end
    NIVirtualScrollView.createChildren(self)
end

local function carried(player,bag)
    local read=D.carriedItems(player,bag)
    return function()
        local item,source,done=read()
        if not item then return nil,done end
        return {item=item,name=item:getDisplayName(),kind=item:getFullType(),texture=item:getTex(),count=1,
            weight=item:getUnequippedWeight(),source=player:isEquipped(item) and "Equipped" or source}
    end
end

local function stored(panel)
    local slots=D.slots(panel.drive)
    local slot,index=1,1
    return function()
        if not slots[slot] then return nil,true end
        local disk=D.disk(slots[slot])
        local key=disk and disk.keys[index]
        if not key then slot,index=slot+1,1 return end
        index=index+1
        local row=disk.rows[key]
        if D.hidden(row.kind) then return end
        return {key=key,disk=disk,index=slot,name=row.name,kind=row.kind,count=row.count,
            weight=row.weight/1000000,source="Slot "..slot}
    end
end

local function before(view,a,b)
    local x,y=a[view.order],b[view.order]
    if x==y then
        if a.lower==b.lower then return a.sequence<b.sequence end
        return a.lower<b.lower
    end
    if view.descending then return x>y end
    return x<y
end

-- Incremental heap sorting keeps one frame from sorting an entire late-game catalogue.
local function push(view,e)
    local heap=view.heap
    local i=#heap+1
    while i>1 do
        local parent=math.floor(i/2)
        if not before(view,e,heap[parent]) then break end
        heap[i]=heap[parent]
        i=parent
    end
    heap[i]=e
end

local function pop(view)
    local heap=view.heap
    local first,last=heap[1],table.remove(heap)
    if #heap>0 then
        local i=1
        while i*2<=#heap do
            local child=i*2
            if child<#heap and before(view,heap[child+1],heap[child]) then child=child+1 end
            if not before(view,heap[child],last) then break end
            heap[i]=heap[child]
            i=child
        end
        heap[i]=last
    end
    return first
end

function View:reload()
    self.selectionVersion=(self.selectionVersion or 0)+1
    self.selected,self.selection,self.anchor=nil,nil,nil
    self.byDisk={}
    self.groups={}
    self.countQueue=self.order=="count" and {} or nil
    self.countIndex=1
    self.heap,self.results,self.preview,self.sequence={},{},{},0
    self.read=self.isCarried and carried(self.panel.player,self.panel.bag) or stored(self.panel)
    self.filter=string.lower(self.search:getInternalText())
    self.scrollOffset,self.smoothScrollY,self.smoothScrollTargetY=0,nil,nil
    self:setDataSource({},true)
    self.pending=true
end

function View:step()
    for i=1,96 do
        if self.read then
            local e,done=self.read()
            if done then self.read=nil end
            if e then
                local meta=metadata(e.kind)
                e.lower,e.category=string.lower(e.name),meta.category
                local matches=self.filter=="" or string.find(string.lower(e.name.." "..e.kind.." "..e.category.." "..e.source),self.filter,1,true)
                if matches then
                    self.sequence=self.sequence+1
                    e.texture,e.sequence=e.texture or meta.texture,self.sequence
                    e.amount=tostring(e.count)
                    local names=self.groups[e.kind] or {}
                    self.groups[e.kind]=names
                    local group=names[e.name]
                    local member=e.item or {disk=e.disk,index=e.index,key=e.key,count=e.count}
                    if group then
                        group.members[#group.members+1]=member
                        group.count=group.count+e.count
                        group.amount=tostring(group.count)
                    else
                        names[e.name]=e
                        e.members={member}
                    end
                    if e.disk then
                        local entries=self.byDisk[e.disk] or {}
                        self.byDisk[e.disk]=entries
                        entries[e.key]={group=group or e,member=member}
                    end
                    if not group then
                        if self.countQueue then self.countQueue[#self.countQueue+1]=e else push(self,e) end
                        if #self.preview<self.poolSize then self.preview[#self.preview+1]=e end
                    end
                end
            end
        elseif self.countQueue then
            local group=self.countQueue[self.countIndex]
            if group then push(self,group) self.countIndex=self.countIndex+1
            else self.countQueue=nil end
        elseif #self.heap>0 then
            local entry=pop(self)
            entry.position=#self.results+1
            self.results[entry.position]=entry
        else
            self.pending=false
            break
        end
    end
    if self.read and #self.preview>0 then
        self:setDataSource(self.preview,false)
    elseif #self.results>0 then
        self:setDataSource(self.results,self.dataSource~=self.results)
    end
end


function View:updateCount(disk,key)
    local entry=self.byDisk[disk] and self.byDisk[disk][key]
    local row=disk.rows[key]
    if self.pending or self.order=="count" or not entry or not row then
        self:reload()
        return
    end
    local group=entry.group
    group.count=group.count+row.count-entry.member.count
    group.amount=tostring(group.count)
    entry.member.count=row.count
    self:setDataSource(self.results,true)
end

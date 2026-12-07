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
    if self.view.selected == e then self:drawRect(0,0,w,self.height,0.85,0.15,0.33,0.36)
    elseif self:isMouseOver() then self:drawRect(0,0,w,self.height,0.65,0.18,0.22,0.24) end
    if e.texture then self:drawTextureScaledAspect(e.texture,5,5,27,27,1,1,1,1) end
    self:drawText(self.title,39,1,0.94,0.95,0.94,1,UIFont.Small)
    self:drawText(self.detail,39,19,0.65,0.73,0.74,1,UIFont.Small)
    self:drawTextRight(e.amount,w-5,3,0.82,0.91,0.88,1,UIFont.Small)
end

function Row:onMouseDown()
    self.view.selected = self.entry
    return true
end

function Row:onMouseDoubleClick()
    self.view.selected=self.entry
    if self.view.isCarried then self.view.panel:deposit() else self.view.panel:transfer(false) end
    return true
end

function View:createChildren()
    self.itemHeight,self.padding = 39,1
    self.onCreateItem = function()
        local row = Row:new(0,0,self.width-16,39)
        row.view,row.background,row.border = self,false,false
        return row
    end
    self.onUpdateItem = function(row,e)
        row.entry = e
        row.title = clipped(e.name,row.width-46-getTextManager():MeasureStringX(UIFont.Small,e.amount))
        local category = e.category~="" and (" / "..e.category) or ""
        row.detail = clipped(e.source..category.." / "..string.format("%.3g",e.weight),row.width-47)
    end
    NIVirtualScrollView.createChildren(self)
end

local function carried(player)
    local queue={{container=player:getInventory(),name="Inventory"}}
    local ci,index=1,0
    return function()
        local source=queue[ci]
        if not source then return nil,true end
        local items=source.container:getItems()
        if index>=items:size() then ci,index=ci+1,0 return end
        local item=items:get(index)
        index=index+1
        local name=item:getDisplayName()
        if instanceof(item,"InventoryContainer") then
            queue[#queue+1]={container=item:getInventory(),name=name}
        end
        local equipped=player:isEquipped(item) or player:isAttachedItem(item)
        return {item=item,name=name,kind=item:getFullType(),texture=item:getTex(),count=1,
            weight=item:getUnequippedWeight(),source=equipped and "Equipped" or source.name}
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
    self.selected=nil
    self.byDisk={}
    self.heap,self.results,self.preview,self.sequence={},{},{},0
    self.read=self.isCarried and carried(self.panel.player) or stored(self.panel)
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
                    e.amount=self.isCarried and "" or tostring(e.count)
                    if e.disk then
                        local entries=self.byDisk[e.disk] or {}
                        self.byDisk[e.disk]=entries
                        entries[e.key]=e
                    end
                    push(self,e)
                    if #self.preview<self.poolSize then self.preview[#self.preview+1]=e end
                end
            end
        elseif #self.heap>0 then
            self.results[#self.results+1]=pop(self)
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
    entry.count,entry.amount=row.count,tostring(row.count)
    self:setDataSource(self.results,true)
end

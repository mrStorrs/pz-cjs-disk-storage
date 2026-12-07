require "CJSDiskDrive"
local D = CJSDiskDrive

function D.craftJob(player,drive)
    local window = ISEntityUI.GetWindowInstance(player:getPlayerNum(),"HandcraftWindow")
    if not window or not window:isVisible() then return nil,"Open Recipes and select a recipe first." end
    local panel = window.handCraftPanel
    local recipe = panel:getSelectedRecipe()
    if not recipe then return nil,"Select a recipe first." end
    local inputs = recipe:getInputs()
    local index,slot,moved = 0,1,0
    local rowIndex,input,missing
    local plan,planned = {},0
    local function finish()
        panel:updateContainers(true)
        panel.logic:setRecipe(recipe)
        return true,string.format("Staged %d items. Craft in the recipe window.",moved)
    end
    return function()
        if not window:isVisible() or recipe ~= panel:getSelectedRecipe() then return true,"Staging cancelled." end
        for step=1,32 do
            if not input then
                if index >= inputs:size() or moved >= 64 then return finish() end
                input = inputs:get(index)
                index = index+1
                missing = 0
                if input:getResourceType()==ResourceType.Item then
                    missing = math.max(0,input:getIntAmount()-panel.logic:getInputCount(input))
                end
                slot,rowIndex = 1,1
            end
            local id = D.slots(drive)[slot]
            if missing <= 0 or not id or moved+planned >= 64 then
                for _,take in ipairs(plan) do
                    moved = moved+D.withdraw(player,take.disk,take.key,take.count)
                end
                plan,planned = {},0
                input = nil
            else
                local disk = D.disk(id)
                local key = disk.keys[rowIndex]
                local row = key and disk.rows[key]
                rowIndex = rowIndex+1
                if not key then
                    slot,rowIndex = slot+1,1
                elseif input:canUseItem(row.kind) then
                    local ok,sample = pcall(cjsDiskDecode,key)
                    if ok and sample and input:canUseItem(sample,player) then
                        local units = 1
                        if instanceof(sample,"DrainableComboItem") and not input:isItemCount() and not input:isKeep() then
                            units = sample:getCurrentUses()
                        end
                        if units > 0 then
                            local count = math.min(row.count,math.ceil(missing/units),64-moved-planned)
                            table.insert(plan,{disk=disk,key=key,count=count})
                            planned = planned+count
                            missing = missing-count*units
                        end
                    end
                end
            end
        end
        return false,"Finding recipe ingredients..."
    end
end

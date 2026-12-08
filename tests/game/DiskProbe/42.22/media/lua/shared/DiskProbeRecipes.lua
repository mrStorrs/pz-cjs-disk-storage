DiskProbeRecipes={}
function DiskProbeRecipes.markedScrap(item)
    return item:hasModData() and item:getModData().probeIngredient==true
end

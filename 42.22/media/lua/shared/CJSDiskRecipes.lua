CJSDiskRecipes = {}

function CJSDiskRecipes.canConsume(item)
    -- A disk carrying a storage key must survive crafting, even if its ledger is unavailable.
    return not item:hasModData() or item:getModData().diskKey == nil
end

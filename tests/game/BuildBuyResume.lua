Events.OnMainMenuEnter.Add(function()
    MainScreen.continueLatestSave(MainScreen.latestSaveGameMode,MainScreen.latestSaveWorld)
end)
local function verify()
    local supply=CJSBuildDiskSupply
    if not supply or not supply.ready() then return end
    Events.OnTick.Remove(verify)
    local expected=getPlayer():getModData().diskProbeNails
    assert(expected>=1000000 and supply.count("Base.Nails")==expected)
    print("DISKPROBE PASS remote Build/Buy stock survived restart")
end
Events.OnGameStart.Add(function() Events.OnTick.Add(verify) end)

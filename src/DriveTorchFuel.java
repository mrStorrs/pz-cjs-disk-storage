package com.cjstorrs.diskstorage;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.IsoPlayer;
import zombie.inventory.InventoryItem;
import zombie.scripting.entity.components.crafting.InputScript;

@Patch(className="zombie.scripting.entity.components.crafting.InputScript", methodName="passesFavoriteTest")
public final class DriveTorchFuel {
    public static IsoPlayer craftingPlayer;

    @LuaMethod(name="cjsDiskTorchPlayer", global=true)
    public static void setPlayer(IsoPlayer player) {
        craftingPlayer = player;
    }

    @Patch.OnExit
    public static void check(@Patch.This InputScript input, @Patch.Argument(0) InventoryItem item,
            @Patch.Return(readOnly=false) boolean allowed) {
        if (!allowed && craftingPlayer != null && "Base.BlowTorch".equals(item.getFullType())
                && item.getOutermostContainer() == craftingPlayer.getInventory()
                && item.isKeepOnDeplete() && input.isUsesPartialItem(item.getScriptItem())
                && !input.isReplace() && !input.hasCreateToItem() && !input.hasConsumeFromItem()) {
            allowed = true;
        }
    }
}

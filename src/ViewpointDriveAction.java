package com.cjstorrs.diskstorage;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.vm.KahluaTable;
import zombie.characters.IsoPlayer;
import zombie.inventory.InventoryItem;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.network.GameClient;

@Patch(className="viewpoint.interact.LootActions", methodName="useWords", strictMatch=true)
public final class ViewpointDriveAction {
    @Patch(className="viewpoint.interact.GamePopups", methodName="popup", strictMatch=true)
    public static final class TerminalPopup {
        @Patch.OnExit
        public static void recognize(@Patch.Argument(0) KahluaTable panel, @Patch.Return(readOnly=false) boolean result) {
            if (!result && panel != null) result = "CJSDiskTerminal".equals(panel.rawget("Type"));
        }
    }

    @Patch.OnExit
    public static void label(@Patch.Argument(0) IsoPlayer player, @Patch.Argument(1) InventoryItem item,
            @Patch.Return(readOnly=false) String result) {
        if (GameClient.client || !"CJSDigital.Drive".equals(item.getFullType())) return;
        IsoWorldInventoryObject world = item.getWorldItem();
        if (world != null && world.getObjectIndex() >= 0 && world.getSquare() != null
                && player.getSquare() != null && player.getZ() == world.getSquare().getZ()
                && player.getSquare().DistToProper(world.getSquare()) <= 2) {
            result = "ContextMenu_CJSDiskOpen";
        }
    }
}

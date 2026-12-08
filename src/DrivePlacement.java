package com.cjstorrs.diskstorage;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.Lua.LuaEventManager;
import zombie.inventory.InventoryItem;
import zombie.iso.objects.IsoWorldInventoryObject;

@Patch(className="zombie.iso.objects.IsoWorldInventoryObject", methodName="addToWorld")
public final class DrivePlacement {
    @Patch.OnExit
    public static void placed(@Patch.This IsoWorldInventoryObject world) {
        InventoryItem item = world.getItem();
        if (item != null && "CJSDigital.Drive".equals(item.getFullType())) {
            LuaEventManager.triggerEvent("OnCJSDiskPlaced", item);
        }
    }

    // Chunk unloading calls removeFromWorld. Only square removal means pickup or destruction.
    @Patch(className="zombie.iso.objects.IsoWorldInventoryObject", methodName="removeFromSquare")
    public static final class Removed {
        @Patch.OnEnter
        public static void removed(@Patch.This IsoWorldInventoryObject world) {
            InventoryItem item = world.getItem();
            if (item != null && "CJSDigital.Drive".equals(item.getFullType())) {
                LuaEventManager.triggerEvent("OnCJSDiskRemoved", item);
            }
        }
    }
}

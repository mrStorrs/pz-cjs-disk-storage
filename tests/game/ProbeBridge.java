package com.cjstorrs.diskprobe;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.world.moddata.GlobalModData;
import java.io.IOException;
public class ProbeBridge {
    @LuaMethod(name="diskProbeViewpointAction",global=true)
    public static String viewpointAction(zombie.characters.IsoPlayer player, zombie.inventory.InventoryItem item)
            throws ReflectiveOperationException {
        var actions = Class.forName("viewpoint.interact.LootActions");
        var label = actions.getDeclaredMethod("useWords", zombie.characters.IsoPlayer.class, zombie.inventory.InventoryItem.class);
        label.setAccessible(true);
        return (String) label.invoke(null, player, item);
    }

    @LuaMethod(name="diskProbeViewpointUse",global=true)
    public static void viewpointUse(zombie.characters.IsoPlayer player, zombie.inventory.InventoryItem item, String label)
            throws ReflectiveOperationException {
        var use = Class.forName("viewpoint.interact.LootActions").getDeclaredMethod("use",
                zombie.characters.IsoPlayer.class, zombie.inventory.InventoryItem.class, String.class);
        use.setAccessible(true);
        use.invoke(null, player, item, label);
    }

    @LuaMethod(name="diskProbeViewpointPopup",global=true)
    public static boolean viewpointPopup(se.krka.kahlua.vm.KahluaTable panel) throws ReflectiveOperationException {
        var popup = Class.forName("viewpoint.interact.GamePopups").getDeclaredMethod("popup", se.krka.kahlua.vm.KahluaTable.class);
        popup.setAccessible(true);
        return (boolean) popup.invoke(null, panel);
    }

    @LuaMethod(name="diskProbeModel",global=true)
    public static boolean model(zombie.inventory.InventoryItem item) {
        var model = zombie.scripting.ScriptManager.instance.getModelScript(item.getWorldStaticModel());
        if (model == null) return false;
        var mesh = zombie.ZomboidFileSystem.instance.activeFileMap;
        return mesh.containsKey(("media/models_x/" + model.getMeshName() + ".x").toLowerCase(java.util.Locale.ROOT))
            && mesh.containsKey(("media/textures/" + model.getTextureName() + ".png").toLowerCase(java.util.Locale.ROOT));
    }

    @LuaMethod(name="diskProbeMeshReady",global=true)
    public static boolean meshReady(String name) {
        var script = zombie.scripting.ScriptManager.instance.getModelScript(name);
        var model = zombie.core.skinnedmodel.ModelManager.instance.loadStaticModel(
            script.getMeshName(), script.getTextureName(), script.getShaderName());
        return model != null && model.mesh != null && model.mesh.isReady();
    }

    @LuaMethod(name="diskProbeSave",global=true)
    public static void save() throws IOException {
        zombie.savefile.PlayerDB.getInstance().saveLocalPlayersForce();
        zombie.GameWindow.save(true);
    }

    @LuaMethod(name="diskProbeReload",global=true)
    public static void reload() throws IOException {
        GlobalModData.instance.save();
        GlobalModData.instance.reset();
        GlobalModData.instance.load();
    }
}

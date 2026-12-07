package com.cjstorrs.diskprobe;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.world.moddata.GlobalModData;
import java.io.IOException;
public class ProbeBridge {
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

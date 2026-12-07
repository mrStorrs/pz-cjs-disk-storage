package com.cjstorrs.diskstorage;

import java.io.IOException;
import java.nio.BufferOverflowException;
import java.nio.ByteBuffer;
import java.util.Arrays;
import java.util.Base64;
import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.inventory.InventoryItem;
import zombie.iso.IsoWorld;

public final class DiskCodec {
    private DiskCodec() {}

    @LuaMethod(name = "cjsDiskEncode", global = true)
    public static String encode(InventoryItem item, boolean interchangeable) throws IOException {
        int id = item.getID();
        try {
            if (interchangeable) item.setID(0);
            for (int bytes = 1024; bytes <= 32768; bytes *= 2) {
                ByteBuffer buffer = ByteBuffer.allocate(bytes);
                try {
                    buffer.putInt(IsoWorld.getWorldVersion());
                    item.saveWithSize(buffer, false);
                    // Kahlua persists string lengths as signed 16-bit UTF-8 byte counts.
                    if (buffer.position() > 24573) throw new IOException("Disk record exceeds save-string limit");
                    return Base64.getEncoder().encodeToString(Arrays.copyOf(buffer.array(), buffer.position()));
                } catch (BufferOverflowException retry) {
                    // A modded item's native save record can exceed the initial allocation.
                }
            }
            throw new IOException("Item exceeds the supported record size");
        } finally {
            item.setID(id);
        }
    }

    @LuaMethod(name = "cjsDiskRetire", global = true)
    public static void retire(InventoryItem item) {
        IsoWorld.instance.currentCell.addToProcessItemsRemove(item);
        zombie.inventory.ItemSoundManager.removeItem(item);
    }

    @LuaMethod(name = "cjsDiskDecode", global = true)
    public static InventoryItem decode(String payload) throws IOException {
        ByteBuffer buffer = ByteBuffer.wrap(Base64.getDecoder().decode(payload));
        return InventoryItem.loadItem(buffer, buffer.getInt());
    }
}

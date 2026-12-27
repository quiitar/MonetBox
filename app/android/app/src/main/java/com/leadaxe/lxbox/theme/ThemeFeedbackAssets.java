package com.leadaxe.lxbox.theme;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

/** Independently checks the tiny PCM subset even at the native playback
 * boundary; native never loads arbitrary media, a URL or a supplied path. */
public final class ThemeFeedbackAssets {
    private ThemeFeedbackAssets() {}
    public static final int MAX_BYTES = 24044;
    public static final int MAX_CUSTOM_TOTAL = 512 * 1024;
    public static final int MAX_CUSTOM_COUNT = 24;

    /** Snapshot only after all count/byte/digest/header bounds are checked. */
    public static Map<String,byte[]> validate(Map<?,?> input) {
        if (input == null || input.size() > MAX_CUSTOM_COUNT + 4) throw new IllegalArgumentException();
        Map<String,byte[]> result = new LinkedHashMap<>();
        int total = 0, customCount = 0;
        for (Map.Entry<?,?> entry : input.entrySet()) {
            if (!(entry.getKey() instanceof String) || !(entry.getValue() instanceof byte[])) throw new IllegalArgumentException();
            String key = (String) entry.getKey();
            byte[] raw = (byte[]) entry.getValue();
            if (raw.length < 1004 || raw.length > MAX_BYTES || (raw.length & 1) != 0) throw new IllegalArgumentException();
            boolean stock = "stock:tick".equals(key) || "stock:pop".equals(key) || "stock:confirm".equals(key) || "stock:soft".equals(key);
            if (!stock) {
                if (key.length() != 64 || !key.matches("[0-9a-f]{64}")) throw new IllegalArgumentException();
                total += raw.length;
                if (++customCount > MAX_CUSTOM_COUNT || total > MAX_CUSTOM_TOTAL) throw new IllegalArgumentException();
            }
            byte[] bytes = raw.clone();
            durationMs(bytes);
            if (!stock && !key.equals(digest(bytes))) throw new IllegalArgumentException();
            result.put(key, bytes);
        }
        return Collections.unmodifiableMap(result);
    }

    public static int durationMs(byte[] bytes) {
        if (bytes == null || bytes.length < 1004 || bytes.length > MAX_BYTES || (bytes.length & 1) != 0) throw new IllegalArgumentException();
        ByteBuffer b = ByteBuffer.wrap(bytes);
        if (b.getInt(0) != 0x52494646 || b.getInt(8) != 0x57415645 ||
            b.getInt(12) != 0x666d7420 || b.getInt(36) != 0x64617461) throw new IllegalArgumentException();
        b.order(ByteOrder.LITTLE_ENDIAN);
        if (b.getInt(4) != bytes.length - 8 || b.getInt(16) != 16 ||
            b.getShort(20) != 1 || b.getShort(22) != 1 || b.getInt(24) != 24000 ||
            b.getInt(28) != 48000 || b.getShort(32) != 2 || b.getShort(34) != 16 ||
            b.getInt(40) != bytes.length - 44) throw new IllegalArgumentException();
        return ((bytes.length - 44) / 2 + 23) / 24;
    }

    private static String digest(byte[] bytes) {
        try {
            byte[] hash = MessageDigest.getInstance("SHA-256").digest(bytes);
            final char[] chars = "0123456789abcdef".toCharArray();
            char[] hex = new char[64];
            for (int i = 0; i < hash.length; i++) {
                hex[2*i] = chars[(hash[i] & 255) >>> 4];
                hex[2*i+1] = chars[hash[i] & 15];
            }
            return new String(hex);
        } catch (NoSuchAlgorithmException failure) { throw new IllegalArgumentException(); }
    }
}

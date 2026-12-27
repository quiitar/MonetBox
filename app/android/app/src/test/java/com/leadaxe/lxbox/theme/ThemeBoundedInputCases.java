package com.leadaxe.lxbox.theme;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.Arrays;

/** Pure JVM fixture cases; Gradle JUnit and a standalone javac runner share them. */
public final class ThemeBoundedInputCases {
    private ThemeBoundedInputCases() {}

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private static final class CountingStream extends InputStream {
        final int size;
        int read;
        boolean closed;
        final boolean shortReads;
        CountingStream(int size, boolean shortReads) { this.size = size; this.shortReads = shortReads; }
        @Override public int read() { return read < size ? ((read++) & 255) : -1; }
        @Override public int read(byte[] bytes, int off, int len) {
            if (read >= size) return -1;
            int n = Math.min(len, size-read);
            if (shortReads) n = Math.min(n, 7);
            for (int i=0;i<n;i++) bytes[off+i]=(byte)((read+i)&255);
            read += n;
            return n;
        }
        @Override public void close() { closed = true; }
    }

    static void exactLimitAndShortReads() {
        check(ThemeBoundedInput.MAX_THEME_BYTES == 4 * 1024 * 1024 &&
            ThemeBoundedInput.MAX_SOUND_BYTES == 512 * 1024 &&
            ThemeBoundedInput.MAX_BACKGROUND_BYTES == 8 * 1024 * 1024,
            "native transport caps unexpectedly changed");
        CountingStream stream = new CountingStream(120, true);
        ThemeBoundedInput.Result result = ThemeBoundedInput.read(stream, 120);
        check(result.status == ThemeBoundedInput.Status.PICKED, "exact byte cap rejected");
        check(result.bytes != null && result.bytes.length == 120, "wrong bytes");
        check(stream.read == 120 && stream.closed, "stream not closed or overread");
        for (int i=0;i<120;i++) check(result.bytes[i] == (byte)i, "wrong payload");
    }

    static void oversizedStopsImmediately() {
        for (int cap : new int[]{13, ThemeBoundedInput.MAX_THEME_BYTES, ThemeBoundedInput.MAX_BACKGROUND_BYTES, ThemeBoundedInput.MAX_SOUND_BYTES}) {
            CountingStream stream = new CountingStream(Integer.MAX_VALUE, false);
            ThemeBoundedInput.Result result = ThemeBoundedInput.read(stream, cap);
            check(result.status == ThemeBoundedInput.Status.TOO_LARGE && result.bytes == null, "oversized data returned");
            check(stream.read == cap+1 && stream.closed, "provider read past cap+1 or left open");
        }
    }

    static void emptyErrorAndZeroRead() {
        CountingStream empty = new CountingStream(0, false);
        check(ThemeBoundedInput.read(empty, 20).status == ThemeBoundedInput.Status.FAILED && empty.closed, "empty stream misreported");
        final boolean[] closed = {false};
        InputStream failing = new InputStream() {
            @Override public int read() throws IOException { throw new IOException("private-secret"); }
            @Override public void close() { closed[0] = true; }
        };
        ThemeBoundedInput.Result failed=ThemeBoundedInput.read(failing,20);
        check(failed.status==ThemeBoundedInput.Status.FAILED && failed.bytes==null && closed[0],"failed provider leaked bytes or not closed");
        // Some broken providers return zero despite nonzero requested length.
        InputStream zero = new ByteArrayInputStream(new byte[]{1,2,3}) {
            @Override public synchronized int read(byte[] b,int off,int len) { return available()>0 ? 0 : -1; }
        };
        ThemeBoundedInput.Result result=ThemeBoundedInput.read(zero,3);
        check(result.status==ThemeBoundedInput.Status.PICKED && Arrays.equals(result.bytes,new byte[]{1,2,3}),"zero-read provider hung or lost data");
    }

    static void interruptedFailsClosed() {
        CountingStream interrupted=new CountingStream(200,false);
        Thread.currentThread().interrupt();
        try {
            ThemeBoundedInput.Result result=ThemeBoundedInput.read(interrupted,100);
            check(result.status==ThemeBoundedInput.Status.CANCELLED && result.bytes==null && interrupted.read==0 && interrupted.closed,"interrupted read was not cancelled");
        } finally { Thread.interrupted(); }
    }

    public static void main(String[] args) {
        exactLimitAndShortReads(); oversizedStopsImmediately(); emptyErrorAndZeroRead(); interruptedFailsClosed();
        System.out.println("4/4 bounded native stream cases passed");
    }
}

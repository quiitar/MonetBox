package com.leadaxe.lxbox.theme;

import java.io.IOException;
import java.io.InputStream;
import java.util.Arrays;

/**
 * Local-only theme document reader. Never allocates from a provider's advertised
 * size, never materializes an unbounded SAF cache file, and reads at most the
 * trusted limit plus one byte. Does not retain a name, path, URI or exception.
 */
public final class ThemeBoundedInput {
    private ThemeBoundedInput() {}

    // Transport only. Dart independently fences v1/v2 to 1,600,000 bytes.
    public static final int MAX_THEME_BYTES = 4 * 1024 * 1024;
    // Raw local WAV source only. Portable cues are at most 24,044 bytes each.
    public static final int MAX_SOUND_BYTES = 512 * 1024;
    // Local gallery source only. Portable PNGs keep their separate 512 KiB cap.
    public static final int MAX_BACKGROUND_BYTES = 8 * 1024 * 1024;

    public enum Status { PICKED, TOO_LARGE, FAILED, CANCELLED }

    public static final class Result {
        public final Status status;
        public final byte[] bytes;

        private Result(Status status, byte[] bytes) {
            this.status = status;
            this.bytes = bytes;
        }
    }

    private static Result status(Status status) { return new Result(status, null); }

    /** Takes ownership of the stream, including on all failure paths. */
    public static Result read(InputStream input, int limit) {
        if (input == null) return status(Status.FAILED);
        try (InputStream stream = input) {
            if (limit < 1 || limit > MAX_BACKGROUND_BYTES) return status(Status.FAILED);
            if (Thread.currentThread().isInterrupted()) return status(Status.CANCELLED);
            // Trusted upper bound: at most 8 MiB + one byte plus the final
            // bounded result, not a doubling ByteArrayOutputStream buffer.
            byte[] buffer = new byte[limit + 1];
            int offset = 0;
            while (offset < buffer.length) {
                if (Thread.currentThread().isInterrupted()) return status(Status.CANCELLED);
                int remaining = buffer.length - offset;
                int count = stream.read(buffer, offset, Math.min(remaining, 8192));
                if (Thread.currentThread().isInterrupted()) return status(Status.CANCELLED);
                if (count == -1) {
                    return offset == 0 ? status(Status.FAILED)
                            : new Result(Status.PICKED, Arrays.copyOf(buffer, offset));
                }
                if (count < -1 || count > Math.min(remaining, 8192)) return status(Status.FAILED);
                if (count == 0) {
                    // Defend against providers violating InputStream's
                    // nonzero-length progress contract. One byte advances
                    // or EOF returns; there is no zero-read spin loop.
                    int single = stream.read();
                    if (Thread.currentThread().isInterrupted()) return status(Status.CANCELLED);
                    if (single == -1) {
                        return offset == 0 ? status(Status.FAILED)
                                : new Result(Status.PICKED, Arrays.copyOf(buffer, offset));
                    }
                    if (single < 0 || single > 255) return status(Status.FAILED);
                    buffer[offset++] = (byte) single;
                } else {
                    offset += count;
                }
            }
            return status(Status.TOO_LARGE);
        } catch (IOException | RuntimeException ignored) {
            return status(Thread.currentThread().isInterrupted() ? Status.CANCELLED : Status.FAILED);
        }
    }
}

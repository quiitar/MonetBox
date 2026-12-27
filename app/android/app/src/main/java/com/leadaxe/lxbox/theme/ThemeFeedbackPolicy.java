package com.leadaxe.lxbox.theme;

import java.util.Map;

/** Independent pure scheduling and safety gate for foreground UI feedback.
 * No audio/vibration API calls, queued requests, timers or device settings.
 */
public final class ThemeFeedbackPolicy {
    public enum Status { PLAYED, BLOCKED, UNREADY }
    public enum Ringer { NORMAL, VIBRATE, SILENT, UNKNOWN }
    // Match the Dart accepted-action budget, not merely a future expiry cap.
    public static final long MAX_DELIVERY_MS = 180;
    private long generation = -1;
    private long blockedThroughGeneration = -1;
    private long focusFloorMs = -1;
    private long serial = 0;
    private long soundUntil = -1;
    private long hapticUntil = -1;
    private boolean resumed = false;
    private boolean windowFocused = false;
    private boolean ready = false;

    public void setResumed(boolean resumed, long nowMs) {
        // A pause destroys the old native scope. Even if Flutter's lifecycle
        // notification arrives later, that same generation cannot prepare
        // again. No accepted generation exists at initial startup (-1).
        if (this.resumed && !resumed && generation >= 0) {
            blockedThroughGeneration = Math.max(blockedThroughGeneration, generation);
        }
        this.resumed = resumed;
        focusFloorMs = Math.max(focusFloorMs, nowMs);
        if (!resumed) {
            windowFocused = false;
            ready = false;
            stopOutputs();
        }
    }

    public void noteWindowFocus(boolean focused, long nowMs) {
        if (focused == windowFocused) return;
        windowFocused = focused;
        focusFloorMs = Math.max(focusFloorMs, nowMs);
        if (!focused) stopOutputs();
    }

    public boolean prepare(long generation) {
        if (!resumed || generation < 0 || generation < this.generation ||
            generation <= blockedThroughGeneration) return false;
        if (generation > this.generation) serial = 0;
        this.generation = generation;
        ready = true;
        return true;
    }

    /** Stale invalidation must never erase a newer generation. */
    public boolean invalidate(long generation) {
        if (generation < this.generation || generation < 0) return false;
        if (generation > this.generation) serial = 0;
        this.generation = generation;
        ready = false;
        stopOutputs();
        return true;
    }

    public Status accept(long generation, long serial, long issuedAtMs, long expiresAtMs, long nowMs, boolean focused) {
        if (generation != this.generation || serial < 1 || serial <= this.serial) return Status.BLOCKED;
        // Consume once even when background/expired/unready: a policy change
        // must never allow a previously dropped activation to be replayed.
        this.serial = serial;
        // The Dart clock is conservatively mapped into native elapsed time.
        // Require an issue *after* the latest focus/resume boundary; an event
        // in the same millisecond is ambiguous and deliberately dropped.
        // Checking the whole original lifetime also prevents a later fresh
        // expiry from disguising an older accepted action.
        if (!resumed || !focused || !windowFocused || nowMs < 0 ||
            issuedAtMs < 0 || issuedAtMs <= focusFloorMs || issuedAtMs > nowMs ||
            expiresAtMs <= nowMs || expiresAtMs - issuedAtMs > MAX_DELIVERY_MS) return Status.BLOCKED;
        return ready ? Status.PLAYED : Status.UNREADY;
    }

    public boolean isReady(long generation) { return ready && resumed && generation == this.generation; }
    public boolean soundBusy(long nowMs) { return nowMs < soundUntil; }
    public boolean hapticBusy(long nowMs) { return nowMs < hapticUntil; }
    public void soundPlayed(long nowMs, int durationMs) {
        soundUntil = nowMs + Math.max(40, Math.min(500, durationMs));
    }
    public void hapticPlayed(long nowMs, int durationMs) {
        hapticUntil = nowMs + Math.max(40, Math.min(180, durationMs));
    }
    public void stopOutputs() { soundUntil = -1; hapticUntil = -1; }

    /** Relative cue level; all slider positions remain proportional while the
     * native tap gain is capped well below full-scale. No stream changes. */
    public static float soundGain(int volumePermille) {
        if (volumePermille < 0 || volumePermille > 1000) throw new IllegalArgumentException();
        return volumePermille * 0.7f / 1000f;
    }

    public static boolean canSound(boolean touchEnabled, boolean volumeEnabled, boolean dndClear, Ringer ringer, boolean supported) {
        return touchEnabled && volumeEnabled && dndClear && ringer == Ringer.NORMAL && supported;
    }
    public static boolean canHaptic(boolean touchEnabled, boolean dndClear, Ringer ringer, boolean supported) {
        return touchEnabled && dndClear && supported && (ringer == Ringer.NORMAL || ringer == Ringer.VIBRATE);
    }

    public static final class Waveform {
        public final long[] timings;
        public final int[] amplitudes;
        public final int totalMs;
        private Waveform(long[] timings, int[] amplitudes, int totalMs) {
            this.timings = timings; this.amplitudes = amplitudes; this.totalMs = totalMs;
        }
    }

    private static int bounded(Object raw, int min, int max) {
        if (!(raw instanceof Integer) && !(raw instanceof Long)) throw new IllegalArgumentException();
        long value = ((Number)raw).longValue();
        if (value < min || value > max) throw new IllegalArgumentException();
        return (int)value;
    }

    /** Same finite p1..p3 wire schema, exact keys, no repeat or untrusted flags. */
    public static Waveform waveform(Map<?,?> pulses) {
        if (pulses == null || pulses.isEmpty() || pulses.size() > 3) throw new IllegalArgumentException();
        int count = pulses.size();
        long[] timings = new long[2 * count];
        int[] amplitudes = new int[2 * count];
        int total = 0;
        for (int i = 0; i < count; i++) {
            Object raw = pulses.get("p" + (i + 1));
            if (!(raw instanceof Map)) throw new IllegalArgumentException();
            Map<?,?> pulse = (Map<?,?>)raw;
            if (pulse.size() != 3 || !pulse.containsKey("durationMs") ||
                !pulse.containsKey("gapAfterMs") || !pulse.containsKey("amplitudePermille")) throw new IllegalArgumentException();
            int duration = bounded(pulse.get("durationMs"), 1, 180);
            int gap = bounded(pulse.get("gapAfterMs"), 0, 180);
            int amplitude = bounded(pulse.get("amplitudePermille"), 1, 1000);
            if (i == count - 1 ? gap != 0 : gap == 0) throw new IllegalArgumentException();
            total += duration + gap;
            if (total > 180) throw new IllegalArgumentException();
            timings[2 * i + 1] = duration;
            amplitudes[2 * i + 1] = Math.max(1, (amplitude * 255 + 500) / 1000);
            if (i < count - 1) timings[2 * i + 2] = gap;
        }
        return new Waveform(timings, amplitudes, total);
    }
}

package com.leadaxe.lxbox.theme;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.security.MessageDigest;
import java.util.LinkedHashMap;
import java.util.Map;

/** Synthetic pulse fixtures, no media taken from a recording. Pure JVM. */
public final class ThemeFeedbackPolicyCases {
    private static void check(boolean ok, String why) { if (!ok) throw new AssertionError(why); }
    private static void rejects(Runnable action) {
        try { action.run(); } catch (IllegalArgumentException expected) { return; }
        throw new AssertionError("unsafe input accepted");
    }
    private static byte[] wav(int samples) {
        ByteBuffer b=ByteBuffer.allocate(44+samples*2).order(ByteOrder.LITTLE_ENDIAN);
        b.put("RIFF".getBytes(java.nio.charset.StandardCharsets.US_ASCII)).putInt(36+samples*2)
         .put("WAVEfmt ".getBytes(java.nio.charset.StandardCharsets.US_ASCII)).putInt(16)
         .putShort((short)1).putShort((short)1).putInt(24000).putInt(48000)
         .putShort((short)2).putShort((short)16)
         .put("data".getBytes(java.nio.charset.StandardCharsets.US_ASCII)).putInt(samples*2);
        return b.array();
    }
    private static String hash(byte[] bytes) {
        try {
            StringBuilder output=new StringBuilder();
            for(byte b:MessageDigest.getInstance("SHA-256").digest(bytes))
                output.append(String.format(java.util.Locale.ROOT,"%02x",b&255));
            return output.toString();
        } catch(Exception failure) { throw new AssertionError(failure); }
    }
    static void generationForegroundDeadline() {
        ThemeFeedbackPolicy gate=new ThemeFeedbackPolicy();
        check(!gate.prepare(1),"cannot prepare paused foreground scope");
        gate.setResumed(true,900); gate.noteWindowFocus(true,901);
        check(gate.prepare(1),"fresh scope missing");
        check(gate.accept(1,1,950,1120,1000,false)==ThemeFeedbackPolicy.Status.BLOCKED,"unfocused allowed");
        check(gate.accept(1,1,950,1120,1000,true)==ThemeFeedbackPolicy.Status.BLOCKED,"focus regain replayed a dropped tap");
        check(gate.accept(1,2,950,1120,1000,true)==ThemeFeedbackPolicy.Status.PLAYED,"valid tap blocked");
        check(gate.accept(1,2,950,1120,1001,true)==ThemeFeedbackPolicy.Status.BLOCKED,"replayed serial");
        check(gate.accept(1,3,950,1000,1001,true)==ThemeFeedbackPolicy.Status.BLOCKED,"stale accepted");
        check(gate.accept(1,4,950,2000,1001,true)==ThemeFeedbackPolicy.Status.BLOCKED,"arbitrary future allowed");
        gate.invalidate(2);
        check(!gate.prepare(1),"stale scope could prepare");
        check(gate.accept(2,1,950,1100,1001,true)==ThemeFeedbackPolicy.Status.UNREADY,"invalidated scope accepted");
        check(gate.prepare(2),"new generation failed");
        check(gate.accept(2,1,950,1100,1001,true)==ThemeFeedbackPolicy.Status.BLOCKED,"prepare replayed an unready tap");
        check(gate.accept(1,2,950,1100,1001,true)==ThemeFeedbackPolicy.Status.BLOCKED,"old play survived generation");
        gate.setResumed(false,1002);
        check(gate.accept(2,2,950,1100,1003,true)==ThemeFeedbackPolicy.Status.BLOCKED,"background played");
        gate.setResumed(true,1004); gate.noteWindowFocus(true,1005);
        check(gate.accept(2,3,1006,1100,1007,true)==ThemeFeedbackPolicy.Status.UNREADY,"resume replayed old prepared state");
        check(!gate.prepare(2),"same generation revived paused scope");
        check(gate.prepare(3),"fresh resume generation failed");
        check(gate.accept(3,1,1006,1100,1007,true)==ThemeFeedbackPolicy.Status.PLAYED,"fresh resume rejected");
    }
    static void focusEpochAndIssuedDeadline() {
        ThemeFeedbackPolicy gate = new ThemeFeedbackPolicy();
        // Startup/onResume must accept the first real generation.
        gate.setResumed(true, 1000);
        gate.noteWindowFocus(true, 1001);
        check(gate.prepare(0), "first scope accidentally blocked on startup");
        check(gate.accept(0,1,1002,1182,1004,true)==ThemeFeedbackPolicy.Status.PLAYED,"fresh post-focus tap rejected");
        // Blur/refocus happens before Flutter can invalidate the generation.
        gate.noteWindowFocus(false, 1010);
        check(gate.accept(0,2,1008,1188,1011,true)==ThemeFeedbackPolicy.Status.BLOCKED,"stored blur ignored");
        gate.noteWindowFocus(true, 1020);
        check(gate.accept(0,3,1009,1189,1021,true)==ThemeFeedbackPolicy.Status.BLOCKED,"old tap replayed after refocus");
        check(gate.accept(0,4,1020,1200,1021,true)==ThemeFeedbackPolicy.Status.BLOCKED,"same-ms focus boundary not conservative");
        check(gate.accept(0,5,1021,1201,1022,true)==ThemeFeedbackPolicy.Status.PLAYED,"new tap after refocus rejected");
        check(gate.accept(0,6,1023,1203,1022,true)==ThemeFeedbackPolicy.Status.BLOCKED,"future-issued tap accepted");
        check(gate.accept(0,7,1021,1202,1022,true)==ThemeFeedbackPolicy.Status.BLOCKED,"over-budget lifetime accepted");
        check(gate.accept(0,8,1021,1021,1022,true)==ThemeFeedbackPolicy.Status.BLOCKED,"invalid expiry accepted");
        gate.setResumed(false, 1030);
        gate.setResumed(true, 1040);
        gate.noteWindowFocus(true, 1041);
        check(!gate.prepare(0),"paused generation can prepare again");
        check(gate.accept(0,9,1042,1222,1043,true)==ThemeFeedbackPolicy.Status.UNREADY,"old generation still ready");
        check(gate.invalidate(1) && gate.prepare(1),"new resume generation could not recover");
        check(gate.accept(1,1,1042,1222,1043,true)==ThemeFeedbackPolicy.Status.PLAYED,"new resume tap blocked");
    }
    static void axisPolicyAndThrottle() {
        check(ThemeFeedbackPolicy.canSound(true,true,true,ThemeFeedbackPolicy.Ringer.NORMAL,true),"normal sound blocked");
        check(!ThemeFeedbackPolicy.canSound(true,true,true,ThemeFeedbackPolicy.Ringer.VIBRATE,true),"vibrate mode made sound");
        check(!ThemeFeedbackPolicy.canSound(true,true,true,ThemeFeedbackPolicy.Ringer.SILENT,true),"silent mode made sound");
        check(!ThemeFeedbackPolicy.canSound(true,false,true,ThemeFeedbackPolicy.Ringer.NORMAL,true),"zero volume made sound");
        check(!ThemeFeedbackPolicy.canSound(true,true,false,ThemeFeedbackPolicy.Ringer.NORMAL,true),"DND made sound");
        check(!ThemeFeedbackPolicy.canSound(false,true,true,ThemeFeedbackPolicy.Ringer.NORMAL,true),"system touch sounds ignored");
        check(!ThemeFeedbackPolicy.canSound(true,true,true,ThemeFeedbackPolicy.Ringer.UNKNOWN,true),"unknown ringer allowed");
        check(ThemeFeedbackPolicy.soundGain(0)==0f && Math.abs(ThemeFeedbackPolicy.soundGain(500)-0.35f)<0.00001f &&
            Math.abs(ThemeFeedbackPolicy.soundGain(1000)-0.7f)<0.00001f,"tap gain must be proportional and bounded");
        rejects(()->ThemeFeedbackPolicy.soundGain(1001));
        check(ThemeFeedbackPolicy.canHaptic(true,true,ThemeFeedbackPolicy.Ringer.VIBRATE,true),"vibrate mode rejected haptic");
        check(!ThemeFeedbackPolicy.canHaptic(true,true,ThemeFeedbackPolicy.Ringer.SILENT,true),"silent allowed haptic");
        check(!ThemeFeedbackPolicy.canHaptic(true,false,ThemeFeedbackPolicy.Ringer.NORMAL,true),"DND allowed haptic");
        check(!ThemeFeedbackPolicy.canHaptic(false,true,ThemeFeedbackPolicy.Ringer.NORMAL,true),"system haptic setting ignored");
        ThemeFeedbackPolicy gate=new ThemeFeedbackPolicy();
        gate.soundPlayed(1000,500); gate.hapticPlayed(1000,80);
        check(gate.soundBusy(1499)&&!gate.soundBusy(1500),"overlap/replay not blocked");
        check(gate.hapticBusy(1079)&&!gate.hapticBusy(1080),"haptic duration gate wrong");
        gate.stopOutputs(); check(!gate.soundBusy(1000)&&!gate.hapticBusy(1000),"stop did not clear busy");
    }
    static void independentWavGateAndSnapshot() {
        byte[] valid=wav(480); String digest=hash(valid);
        Map<String,byte[]> accepted=ThemeFeedbackAssets.validate(Map.of(digest,valid,"stock:tick",wav(600)));
        valid[0]=0;
        check(accepted.get(digest)[0]=='R'&&ThemeFeedbackAssets.durationMs(accepted.get(digest))==20,"mutable or wrong sample count");
        rejects(()->ThemeFeedbackAssets.validate(Map.of(digest,valid)));
        rejects(()->ThemeFeedbackAssets.validate(Map.of("stock:unknown",wav(480))));
        rejects(()->ThemeFeedbackAssets.validate(Map.of("f".repeat(64),wav(480))));
        for(int offset:new int[]{0,4,8,12,16,20,22,24,28,32,34,36,40}) {
            byte[] corrupt=wav(480); corrupt[offset]^=1;
            rejects(()->ThemeFeedbackAssets.validate(Map.of(hash(corrupt),corrupt)));
        }
        byte[] longClip=wav(12001); rejects(()->ThemeFeedbackAssets.validate(Map.of(hash(longClip),longClip)));
        Map<String,byte[]> large=new LinkedHashMap<>();
        for(int i=0;i<22;i++) {byte[] bytes=wav(12000); bytes[44]=(byte)i; large.put(hash(bytes),bytes);}
        rejects(()->ThemeFeedbackAssets.validate(large));
        Map<String,byte[]> many=new LinkedHashMap<>();
        for(int i=0;i<25;i++) {byte[] bytes=wav(480); bytes[44]=(byte)i; many.put(hash(bytes),bytes);}
        rejects(()->ThemeFeedbackAssets.validate(many));
    }
    static void waveformsAreBoundedNonRepeating() {
        Map<String,Integer> first=Map.of("durationMs",20,"gapAfterMs",10,"amplitudePermille",400);
        Map<String,Integer> last=Map.of("durationMs",30,"gapAfterMs",0,"amplitudePermille",1000);
        ThemeFeedbackPolicy.Waveform wave=ThemeFeedbackPolicy.waveform(Map.of("p1",first,"p2",last));
        check(java.util.Arrays.equals(wave.timings,new long[]{0,20,10,30}),"gap semantics");
        check(java.util.Arrays.equals(wave.amplitudes,new int[]{0,102,0,255})&&wave.totalMs==60,"amplitude/duration semantics");
        rejects(()->ThemeFeedbackPolicy.waveform(Map.of("p2",last)));
        rejects(()->ThemeFeedbackPolicy.waveform(Map.of("p1",first)));
        rejects(()->ThemeFeedbackPolicy.waveform(Map.of("p1",Map.of("durationMs",181,"gapAfterMs",0,"amplitudePermille",1000))));
        rejects(()->ThemeFeedbackPolicy.waveform(Map.of("p1",Map.of("durationMs",20,"gapAfterMs",0,"amplitudePermille",0))));
        rejects(()->ThemeFeedbackPolicy.waveform(Map.of("p1",Map.of("durationMs",20,"gapAfterMs",0,"amplitudePermille",1000,"repeat",1))));
    }
    public static void main(String[] args) {
        generationForegroundDeadline();focusEpochAndIssuedDeadline();axisPolicyAndThrottle();independentWavGateAndSnapshot();waveformsAreBoundedNonRepeating();
        System.out.println("5/5 native feedback policy cases passed");
    }
}

import 'dart:math' as math;
import 'dart:typed_data';

import '../../models/theme_feedback.dart';
import 'canonical_wav.dart';

/// Original, tiny non-musical interface sounds. Generated once as canonical
/// mono PCM for the same bounded sonification driver as local user clips.
/// No external sample, melody, file, microphone or network dependency.
abstract final class ThemeFeedbackStockClips {
  static final _stock = <ThemeFeedbackEarcon, Uint8List>{
    for (final earcon in ThemeFeedbackEarcon.values) earcon: _render(earcon),
  };

  static Uint8List bytes(ThemeFeedbackEarcon earcon) => _stock[earcon]!;

  static Uint8List _render(ThemeFeedbackEarcon earcon) {
    // Short, non-repeating transients: a crisp tick, softer papery pop,
    // restrained resonant confirmation and muted soft touch. None is a
    // notification/alarm or multi-note melody.
    final (
      milliseconds,
      peak,
      frequency,
      drift,
      decay,
      noiseMix,
    ) = switch (earcon) {
      ThemeFeedbackEarcon.tick => (34, .28, 2200.0, -800.0, 7.0, .62),
      ThemeFeedbackEarcon.pop => (72, .35, 510.0, -190.0, 4.8, .26),
      ThemeFeedbackEarcon.confirm => (116, .32, 830.0, -140.0, 4.2, .14),
      ThemeFeedbackEarcon.soft => (54, .18, 360.0, -80.0, 5.7, .48),
    };
    const rate = CanonicalWav.sampleRate;
    final samples = milliseconds * rate ~/ 1000;
    final output = Uint8List(CanonicalWav.headerBytes + samples * 2);
    final b = ByteData.sublistView(output);
    b
      ..setUint32(0, 0x52494646)
      ..setUint32(4, output.length - 8, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, rate, Endian.little)
      ..setUint32(28, rate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, samples * 2, Endian.little);

    var seed = 0x7349a531 + earcon.index * 7919;
    var low = 0.0;
    final totalSeconds = samples / rate;
    for (var i = 1; i < samples - 1; i++) {
      // Fixed-width deterministic noise, softened to avoid a harsh buzz.
      seed = (1664525 * seed + 1013904223) & 0xffffffff;
      final noise = (seed / 0x7fffffff - 1.0).clamp(-1.0, 1.0);
      low = .45 * low + .55 * noise;
      final dry = earcon == ThemeFeedbackEarcon.tick
          ? (noise - low).clamp(-1.0, 1.0)
          : low;
      final t = i / rate;
      final u = i / (samples - 1);
      final attack = math.min(1.0, t / .0018);
      final release = math.min(1.0, (totalSeconds - t) / .006);
      final envelope = attack * release * math.exp(-decay * u);
      final phase =
          2 * math.pi * (frequency * t + .5 * drift / totalSeconds * t * t);
      final ring = .82 * math.sin(phase) + .18 * math.sin(2.0 * phase);
      final value =
          peak * envelope * ((1.0 - noiseMix) * ring + noiseMix * dry);
      b.setInt16(
        CanonicalWav.headerBytes + i * 2,
        (value.clamp(-.45, .45) * 32767).round(),
        Endian.little,
      );
    }
    CanonicalWav.validate(output);
    return output.asUnmodifiableView();
  }
}

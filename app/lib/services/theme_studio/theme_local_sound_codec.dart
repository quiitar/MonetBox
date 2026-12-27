import 'dart:math' as math;
import 'dart:typed_data';

import 'canonical_wav.dart';

export 'canonical_wav.dart' show ThemeLocalSoundCode, ThemeLocalSoundException;

/// A local selection normalizer only. Bound the RIFF container, discard every
/// optional chunk, downmix/resample short integer PCM ourselves and make a
/// fresh canonical clip. Never invoke a general-purpose/native audio decoder
/// on arbitrary user documents. Longer sounds are rejected, not silently cut.
abstract final class ThemeLocalSoundCodec {
  static const maxSourceBytes = 512 * 1024;
  static const _maxChunks = 64;
  static const _maxPeak = 24575; // ~75% of full signed-16 scale, no gain boost.
  static const _fadeFrames = 72; // 3 ms at 24 kHz to avoid abrupt edges.

  static Uint8List normalize(Uint8List input) {
    if (input.length > maxSourceBytes) {
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.tooLarge);
    }
    if (input.length < 12) {
      _unsupported();
    }
    final b = ByteData.sublistView(input);
    if (b.getUint32(0) != 0x52494646 || b.getUint32(8) != 0x57415645) {
      _unsupported();
    }
    if (b.getUint32(4, Endian.little) != input.length - 8) _invalid();

    var channels = 0, rate = 0, start = 0, dataLength = 0;
    var pos = 12;
    final tags = <int>{};
    while (pos < input.length) {
      if (input.length - pos < 8 || tags.length >= _maxChunks) _invalid();
      final tag = b.getUint32(pos);
      // A RIFF FourCC is four printable ASCII bytes, usually space-padded.
      for (var i = 0; i < 4; i++) {
        final c = input[pos + i];
        if (c < 0x20 || c > 0x7e) _invalid();
      }
      if (!tags.add(tag)) _invalid();
      final length = b.getUint32(pos + 4, Endian.little);
      final offset = pos + 8;
      if (length > input.length - offset) _invalid();
      final end = offset + length;
      if (length.isOdd && (end >= input.length || input[end] != 0)) {
        _invalid();
      }
      switch (tag) {
        case 0x666d7420: // fmt
          // WAVEFORMAT (16 bytes), or WAVEFORMATEX with zero extension.
          if (length != 16 && length != 18) _unsupported();
          if (length == 18 && b.getUint16(offset + 16, Endian.little) != 0) {
            _unsupported();
          }
          if (b.getUint16(offset, Endian.little) != 1 ||
              b.getUint16(offset + 14, Endian.little) != 16) {
            _unsupported();
          }
          channels = b.getUint16(offset + 2, Endian.little);
          rate = b.getUint32(offset + 4, Endian.little);
          if (channels < 1 || channels > 2 || rate < 8000 || rate > 48000) {
            _unsupported();
          }
          if (b.getUint16(offset + 12, Endian.little) != channels * 2 ||
              b.getUint32(offset + 8, Endian.little) != rate * channels * 2) {
            _invalid();
          }
        case 0x64617461: // data
          if (channels == 0 || length == 0 || length % (channels * 2) != 0) {
            _invalid();
          }
          start = offset;
          dataLength = length;
        default:
          // Optional chunks are skipped by the validated length only; we
          // don't parse their contents or copy them into the portable result.
          break;
      }
      pos = end + (length & 1);
    }
    if (channels == 0 || start == 0 || pos != input.length) _invalid();
    final frames = dataLength ~/ (channels * 2);
    if (frames * 1000 < rate * 20 || frames * 1000 > rate * 500) {
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.duration);
    }
    final samples = Float64List(frames);
    for (var i = 0; i < frames; i++) {
      final offset = start + i * channels * 2;
      final left = b.getInt16(offset, Endian.little);
      samples[i] = channels == 1
          ? left.toDouble()
          : (left + b.getInt16(offset + 2, Endian.little)) / 2;
    }
    final output = _resample(samples, rate);
    final bytes = _encode(output);
    CanonicalWav.validate(bytes);
    return bytes.asUnmodifiableView();
  }

  static Float64List _resample(Float64List samples, int rate) {
    const target = CanonicalWav.sampleRate;
    if (rate == target) return samples;
    final count = (samples.length * target / rate).round();
    final result = Float64List(count);
    for (var i = 0; i < count; i++) {
      final start = i * rate;
      if (rate > target) {
        // Area-average source frames over each destination interval. Working
        // in exact rational integer units avoids drift or oversized windows.
        final end = math.min(start + rate, samples.length * target);
        var area = 0.0;
        for (var pos = start; pos < end;) {
          final source = pos ~/ target;
          final next = math.min(end, (source + 1) * target);
          area += samples[source] * (next - pos);
          pos = next;
        }
        result[i] = area / (end - start);
      } else {
        final left = math.min(start ~/ target, samples.length - 1);
        final right = math.min(left + 1, samples.length - 1);
        final weight = (start % target) / target;
        result[i] = samples[left] * (1 - weight) + samples[right] * weight;
      }
    }
    return result;
  }

  static Uint8List _encode(Float64List samples) {
    final length = samples.length * 2;
    final bytes = ByteData(CanonicalWav.headerBytes + length)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, 36 + length, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, CanonicalWav.sampleRate, Endian.little)
      ..setUint32(28, CanonicalWav.sampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, length, Endian.little);
    var peak = 0.0;
    for (final sample in samples) {
      peak = math.max(peak, sample.abs());
    }
    final gain = peak > _maxPeak ? _maxPeak / peak : 1.0;
    for (var i = 0; i < samples.length; i++) {
      final edge = math.min(i, samples.length - 1 - i);
      final envelope = math.min(1.0, edge / _fadeFrames);
      final value = (samples[i] * gain * envelope).round();
      bytes.setInt16(CanonicalWav.headerBytes + i * 2, value, Endian.little);
    }
    return bytes.buffer.asUint8List();
  }

  static Never _invalid() =>
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.invalid);
  static Never _unsupported() =>
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.unsupported);
}

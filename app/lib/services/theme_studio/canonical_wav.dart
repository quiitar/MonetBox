import 'dart:typed_data';

/// Stable, safe-to-localize error categories; no input bytes/metadata/paths.
enum ThemeLocalSoundCode { tooLarge, unsupported, duration, invalid }

final class ThemeLocalSoundException implements Exception {
  const ThemeLocalSoundException(this.code);
  final ThemeLocalSoundCode code;

  @override
  String toString() => 'ThemeLocalSoundException(${code.name})';
}

/// The exact portable clip subset, not a generic WAV decoder. No optional
/// chunks, metadata, alternate encodings, paths or trailing data are allowed.
abstract final class CanonicalWav {
  static const sampleRate = 24000;
  static const minSamples = 480;
  static const maxSamples = 12000;
  static const headerBytes = 44;
  static const maxBytes = headerBytes + 2 * maxSamples;

  static int validate(Uint8List bytes) {
    if (bytes.length < headerBytes + 2 * minSamples ||
        bytes.length > maxBytes ||
        bytes.length.isOdd) {
      _invalid();
    }
    final b = ByteData.sublistView(bytes);
    if (b.getUint32(0) != 0x52494646 || // RIFF
        b.getUint32(4, Endian.little) != bytes.length - 8 ||
        b.getUint32(8) != 0x57415645 || // WAVE
        b.getUint32(12) != 0x666d7420 || // fmt
        b.getUint32(16, Endian.little) != 16 ||
        b.getUint16(20, Endian.little) != 1 || // linear integer PCM
        b.getUint16(22, Endian.little) != 1 ||
        b.getUint32(24, Endian.little) != sampleRate ||
        b.getUint32(28, Endian.little) != sampleRate * 2 ||
        b.getUint16(32, Endian.little) != 2 ||
        b.getUint16(34, Endian.little) != 16 ||
        b.getUint32(36) != 0x64617461 || // data
        b.getUint32(40, Endian.little) != bytes.length - headerBytes) {
      _invalid();
    }
    return (bytes.length - headerBytes) ~/ 2;
  }

  static Never _invalid() =>
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.invalid);
}

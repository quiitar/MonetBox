import 'dart:typed_data';

import 'package:lxbox/services/theme_studio/canonical_wav.dart';
import 'package:lxbox/services/theme_studio/theme_local_sound_codec.dart';

void checkWav(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

/// Test-only RIFF fixture builder; clips are synthetic constant/pulse samples,
/// not content taken from a song/recording.
Uint8List makeWav({
  int sampleRate = 24000,
  int channels = 1,
  int samples = 480,
  int format = 1,
  int bits = 16,
  int Function(int frame, int channel)? value,
  int? byteRate,
  int? blockAlign,
  List<(String, Uint8List)> metadata = const [],
  bool metadataFirst = false,
  bool extendedFmt = false,
}) {
  final fmt = ByteData(extendedFmt ? 18 : 16)
    ..setUint16(0, format, Endian.little)
    ..setUint16(2, channels, Endian.little)
    ..setUint32(4, sampleRate, Endian.little)
    ..setUint32(8, byteRate ?? sampleRate * channels * 2, Endian.little)
    ..setUint16(12, blockAlign ?? channels * 2, Endian.little)
    ..setUint16(14, bits, Endian.little);
  final data = ByteData(samples * channels * 2);
  for (var i = 0; i < samples; i++) {
    for (var c = 0; c < channels; c++) {
      data.setInt16(
        (i * channels + c) * 2,
        value?.call(i, c) ?? 10000,
        Endian.little,
      );
    }
  }
  final body = BytesBuilder()..add('WAVE'.codeUnits);
  void chunk(String tag, Uint8List bytes) {
    body.add(tag.codeUnits);
    body.add(
      (ByteData(
        4,
      )..setUint32(0, bytes.length, Endian.little)).buffer.asUint8List(),
    );
    body.add(bytes);
    if (bytes.length.isOdd) body.addByte(0);
  }

  if (metadataFirst) {
    for (final (tag, bytes) in metadata) {
      chunk(tag, bytes);
    }
  }
  chunk('fmt ', fmt.buffer.asUint8List());
  chunk('data', data.buffer.asUint8List());
  if (!metadataFirst) {
    for (final (tag, bytes) in metadata) {
      chunk(tag, bytes);
    }
  }
  final bytes = body.takeBytes();
  return Uint8List.fromList([
    ...'RIFF'.codeUnits,
    ...(ByteData(
      4,
    )..setUint32(0, bytes.length, Endian.little)).buffer.asUint8List(),
    ...bytes,
  ]);
}

void rejectsCanonical(Uint8List input) {
  try {
    CanonicalWav.validate(input);
  } on ThemeLocalSoundException catch (error) {
    checkWav(
      error.code == ThemeLocalSoundCode.invalid,
      'wrong canonical status',
    );
    return;
  }
  throw StateError('malformed/noncanonical WAV accepted');
}

void rejectsLocal(Uint8List input, ThemeLocalSoundCode code) {
  try {
    ThemeLocalSoundCodec.normalize(input);
  } on ThemeLocalSoundException catch (error) {
    checkWav(
      error.code == code,
      'wrong local status: ${error.code}, expected $code',
    );
    return;
  }
  throw StateError('unsafe local WAV accepted');
}

int pcm(Uint8List bytes, int frame) =>
    ByteData.sublistView(bytes).getInt16(44 + 2 * frame, Endian.little);

final themeWavCases = <(String, void Function())>[
  (
    'canonical WAV accepts exactly 480 to 12000 mono 24kHz PCM16 frames',
    () {
      for (final count in [480, 12000]) {
        final wav = makeWav(
          samples: count,
          value: (i, _) => i.isEven ? -32768 : 32767,
        );
        checkWav(
          wav.length == 44 + count * 2 && CanonicalWav.validate(wav) == count,
          'canonical sample count mismatch',
        );
        checkWav(
          pcm(wav, 0) == -32768 && pcm(wav, 1) == 32767,
          'signed PCM lost',
        );
      }
    },
  ),
  (
    'portable WAV rejects duration, metadata, alternate PCM, extensions and trailing payload',
    () {
      for (final wav in [
        makeWav(samples: 479),
        makeWav(samples: 12001),
        makeWav(channels: 2),
        makeWav(sampleRate: 48000, samples: 960),
        makeWav(format: 3),
        makeWav(bits: 8),
        makeWav(extendedFmt: true),
        makeWav(
          metadata: [
            ('LIST', Uint8List.fromList([1, 2, 3])),
          ],
        ),
        Uint8List.fromList([...makeWav(), 0]),
        makeWav().sublist(0, 100),
      ]) {
        rejectsCanonical(wav);
      }
    },
  ),
  (
    'canonical RIFF and fmt/data integer fields must be exact',
    () {
      for (final offset in [0, 4, 8, 12, 16, 20, 22, 24, 28, 32, 34, 36, 40]) {
        final wav = makeWav();
        wav[offset] ^= 1;
        rejectsCanonical(wav);
      }
    },
  ),
  (
    'local 48k stereo uses signed area-downmixed PCM and strips metadata',
    () {
      final input = makeWav(
        sampleRate: 48000,
        channels: 2,
        samples: 960,
        value: (i, c) => (c == 0 ? 8000 : 4000) + (i.isOdd ? 2000 : -2000),
        metadata: [('LIST', Uint8List.fromList('private-name-path'.codeUnits))],
      );
      final output = ThemeLocalSoundCodec.normalize(input);
      checkWav(CanonicalWav.validate(output) == 480, 'wrong normalized length');
      checkWav(pcm(output, 100) == 6000, 'not anti-aliased/downmixed');
      checkWav(
        !String.fromCharCodes(output).contains('private-name-path'),
        'metadata leaked',
      );
      checkWav(
        pcm(output, 0) == 0 && pcm(output, 479) == 0,
        'edge ramp missing',
      );
    },
  ),
  (
    'local 8k mono is resampled without amplifying quiet PCM',
    () {
      final output = ThemeLocalSoundCodec.normalize(
        makeWav(sampleRate: 8000, samples: 160, value: (i, _) => i * 10),
      );
      checkWav(
        CanonicalWav.validate(output) == 480,
        'wrong upsampling duration',
      );
      checkWav(
        pcm(output, 240) == 800 && pcm(output, 241) == 803,
        'expected interpolation without gain boost',
      );
    },
  ),
  (
    'local normalization applies peak guard and fade, without mutating input',
    () {
      final input = makeWav(value: (_, c) => -32768);
      final snapshot = input.toList();
      final output = ThemeLocalSoundCodec.normalize(input);
      checkWav(pcm(output, 100) == -24575, 'bounded signed peak');
      checkWav(
        pcm(output, 12).abs() < pcm(output, 100).abs(),
        'fade should be continuous',
      );
      checkWav(input.join(',') == snapshot.join(','), 'mutated user input');
    },
  ),
  (
    'local accepts bounded odd padded chunks before fmt and standard zero extension',
    () {
      final output = ThemeLocalSoundCodec.normalize(
        makeWav(
          metadataFirst: true,
          extendedFmt: true,
          metadata: [
            ('JUNK', Uint8List.fromList([7, 8, 9])),
          ],
        ),
      );
      checkWav(CanonicalWav.validate(output) == 480, 'lost valid padded PCM');
    },
  ),
  (
    'local rejects unsupported containers, codecs, sample rates, channels and depth',
    () {
      for (final wav in [
        Uint8List.fromList('ID3not-a-WAV'.codeUnits),
        makeWav(format: 3),
        makeWav(sampleRate: 96000, samples: 1920),
        makeWav(sampleRate: 4000),
        makeWav(channels: 3),
        makeWav(bits: 24),
      ]) {
        rejectsLocal(wav, ThemeLocalSoundCode.unsupported);
      }
    },
  ),
  (
    'local rejects clips outside duration bounds or oversized raw sources',
    () {
      for (final wav in [makeWav(samples: 479), makeWav(samples: 12001)]) {
        rejectsLocal(wav, ThemeLocalSoundCode.duration);
      }
      rejectsLocal(Uint8List(524289), ThemeLocalSoundCode.tooLarge);
    },
  ),
  (
    'malformed RIFF lengths, duplicate chunks, fmt arithmetic and padding fail closed',
    () {
      final huge = makeWav();
      ByteData.sublistView(huge).setUint32(40, 0xffffffff, Endian.little);
      final badPad = makeWav(
        metadata: [
          ('JUNK', Uint8List.fromList([1])),
        ],
      );
      badPad[badPad.length - 1] = 9;
      final many = makeWav(
        metadata: [
          for (var i = 0; i < 63; i++)
            ('x${i.toString().padLeft(3, '0')}', Uint8List(0)),
        ],
      );
      final wrongOrder = makeWav();
      wrongOrder.setRange(12, 16, 'data'.codeUnits);
      for (final wav in [
        makeWav(byteRate: 1),
        makeWav(blockAlign: 4),
        huge,
        makeWav(metadata: [('data', Uint8List(0))]),
        makeWav(metadata: [('fmt ', Uint8List(16))]),
        makeWav(metadata: [('JUNK', Uint8List(2)), ('JUNK', Uint8List(4))]),
        makeWav(metadata: [('L\u0000ST', Uint8List(2))]),
        Uint8List.fromList([...makeWav(), 0]),
        makeWav().sublist(0, 100),
        badPad,
        many,
        wrongOrder,
      ]) {
        rejectsLocal(wav, ThemeLocalSoundCode.invalid);
      }
    },
  ),
];

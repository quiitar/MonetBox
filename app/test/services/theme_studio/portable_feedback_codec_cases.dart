import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_local_sound_codec.dart';

import 'portable_primitives_cases.dart' show check;
import 'theme_wav_cases.dart' show makeWav;

Map<String, dynamic> _v3([Map<String, Object?> clips = const {}]) =>
    (jsonDecode(
            File(
              'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>)
      ..['schemaVersion'] = 3
      ..['feedback'] = {
        'defaults': {},
        'groups': {},
        'actions': {},
        'clips': clips,
      };
Uint8List _json(Map<String, dynamic> value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));
Map<String, Object?> _descriptor(Uint8List wav, {String? digest}) => {
  'mimeType': 'audio/wav',
  'bytes': wav.length,
  'sha256': digest ?? sha256.convert(wav).toString(),
  'sampleCount': (wav.length - 44) ~/ 2,
  'data': base64Encode(wav),
};
Map<String, Object?> _clips(Iterable<Uint8List> wavs) => {
  for (final wav in wavs) sha256.convert(wav).toString(): _descriptor(wav),
};
Future<void> _rejects(
  Future<Object?> Function() task, {
  ThemeFormatCode? code,
}) async {
  try {
    await task();
  } on ThemeFormatException catch (error) {
    check(
      code == null || error.code == code,
      'wrong error ${error.code}; want $code',
    );
    return;
  }
  throw StateError('Expected strict codec rejection');
}

final portableFeedbackCodecCases = <(String, Future<void> Function())>[
  (
    'local WAV conversion and canonical verification snapshot user input before await',
    () async {
      final source = makeWav(sampleRate: 48000, channels: 2, samples: 960);
      final pending = PortableThemeCodec.normalizeSound(source);
      source.fillRange(0, source.length, 0);
      final clip = await pending;
      final bytes = await PortableThemeCodec.verifiedSoundBytes(clip);
      check(
        clip.sampleCount == 480 &&
            clip.bytes == 1004 &&
            clip.sha256 == sha256.convert(bytes).toString(),
        'normalized descriptor',
      );
      try {
        bytes[0] = 0;
        throw StateError('mutable verified bytes');
      } on UnsupportedError {
        /* expected */
      }
      final original = makeWav();
      final exact = PortableThemeCodec.decodeSound(original);
      original.fillRange(0, original.length, 0);
      final canonical = await exact;
      check(
        canonical.data == base64Encode(makeWav()),
        'canonical snapshot lost',
      );
      try {
        await PortableThemeCodec.normalizeSound(makeWav(samples: 479));
        throw StateError('long/short accepted');
      } on ThemeLocalSoundException catch (error) {
        check(
          error.code == ThemeLocalSoundCode.duration,
          'typed local error lost',
        );
      }
    },
  ),
  (
    'v3 can configure every stable action and preserve one shared clip in deterministic round trip',
    () async {
      final wave = makeWav();
      final digest = sha256.convert(wave).toString();
      final raw = _v3(_clips([wave]));
      Map<String, Object?> cue() => {
        'sound': {'mode': 'clip', 'sha256': digest, 'volumePermille': 350},
        'haptic': {
          'mode': 'pattern',
          'pulses': {
            for (var i = 1; i <= 3; i++)
              'p$i': {
                'durationMs': 20,
                'gapAfterMs': i == 3 ? 0 : 15,
                'amplitudePermille': 400,
              },
          },
        },
      };
      raw['feedback']['defaults'] = cue();
      raw['feedback']['groups'] = {
        for (final g in ThemeFeedbackGroup.values) g.name: cue(),
      };
      raw['feedback']['actions'] = {
        for (final a in ThemeFeedbackAction.values) a.wireName: cue(),
      };
      final decoded = await PortableThemeCodec.decode(_json(raw));
      check(
        decoded.wireSchemaVersion == 3 &&
            decoded.feedback.actions.length ==
                ThemeFeedbackAction.values.length &&
            decoded.feedback.clips.length == 1,
        'full registry or dedup lost',
      );
      final encoded = await PortableThemeCodec.encode(decoded);
      check(
        await PortableThemeCodec.decode(encoded) == decoded,
        'v3 re-export mismatch',
      );
      check(
        base64Encode(encoded) ==
            base64Encode(await PortableThemeCodec.encode(decoded)),
        'nondeterministic export',
      );
      final emptied = decoded.copyWith(feedback: ThemeFeedback.empty);
      check(
        (await PortableThemeCodec.decode(
              await PortableThemeCodec.encode(emptied),
            )).wireSchemaVersion ==
            3,
        'silent downgrade',
      );
    },
  ),
  (
    'portable rejects well-hashed malformed WAV and digest mismatch on import and export',
    () async {
      final wave = makeWav();
      final falseHash = '0' * 64;
      final corrupt = makeWav()..[12] = 0;
      for (final (clips, code) in [
        (
          {falseHash: _descriptor(wave, digest: falseHash)},
          ThemeFormatCode.integrityMismatch,
        ),
        (_clips([corrupt]), ThemeFormatCode.invalidProfile),
      ]) {
        final raw = _v3(clips);
        await _rejects(() => PortableThemeCodec.decode(_json(raw)), code: code);
        final typed = ThemeProfile.fromJson(raw);
        await _rejects(() => PortableThemeCodec.encode(typed), code: code);
        final typedClip = typed.feedback.clips.values.single;
        await _rejects(
          () => PortableThemeCodec.verifiedSoundBytes(typedClip),
          code: code,
        );
      }
      await _rejects(
        () => PortableThemeCodec.decodeSound(corrupt),
        code: ThemeFormatCode.invalidProfile,
      );
    },
  ),
  (
    'v3 clip references, count, byte total and media descriptors fail closed',
    () async {
      final orphan = _v3();
      orphan['feedback']['defaults'] = {
        'sound': {'mode': 'clip', 'sha256': 'a' * 64, 'volumePermille': 300},
      };
      final clip = makeWav();
      final hash = sha256.convert(clip).toString();
      final wrongKey = _v3({('b' * 64): _descriptor(clip)});
      final badMime = _v3({
        hash: _descriptor(clip)..['mimeType'] = 'audio/mp3',
      });
      final badCount = _v3({hash: _descriptor(clip)..['sampleCount'] = 999});
      final badBase64 = _v3({
        hash: _descriptor(clip)
          ..['data'] = base64Encode(
            clip,
          ).replaceFirst('U', '/').replaceFirst('=', '_'),
      });
      final overCount = _v3(
        _clips([for (var i = 0; i < 25; i++) makeWav(value: (_, _) => i)]),
      );
      final overBytes = _v3(
        _clips([
          for (var i = 0; i < 22; i++)
            makeWav(samples: 12000, value: (_, _) => i),
        ]),
      );
      for (final raw in [
        orphan,
        wrongKey,
        badMime,
        badCount,
        badBase64,
        overCount,
        overBytes,
      ]) {
        await _rejects(
          () => PortableThemeCodec.decode(_json(raw)),
          code: ThemeFormatCode.invalidProfile,
        );
      }
      final nearCap = _v3(
        _clips([
          for (var i = 0; i < 21; i++)
            makeWav(samples: 12000, value: (_, _) => i),
        ]),
      );
      check(
        (await PortableThemeCodec.decode(
              _json(nearCap),
            )).feedback.clips.length ==
            21,
        'legitimate audio budget rejected',
      );
    },
  ),
  (
    'v3 manifest expands transport without expanding legacy or community forms',
    () async {
      final v3 = _json(_v3());
      final large = Uint8List(1600001)
        ..fillRange(0, 1600001, 0x20)
        ..setRange(0, v3.length, v3);
      check(
        (await PortableThemeCodec.decode(large)).wireSchemaVersion == 3,
        'v3 byte envelope',
      );
      final legacy = File(
        'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
      ).readAsBytesSync();
      large.fillRange(0, large.length, 0x20);
      large.setRange(0, legacy.length, legacy);
      await _rejects(
        () => PortableThemeCodec.decode(large),
        code: ThemeFormatCode.tooLarge,
      );
      final unexpected = _v3()..['schemaVersion'] = 2;
      await _rejects(
        () => PortableThemeCodec.decode(_json(unexpected)),
        code: ThemeFormatCode.invalidProfile,
      );
    },
  ),
];

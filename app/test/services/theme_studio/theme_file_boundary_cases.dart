import 'dart:io';
import 'dart:typed_data';

import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_file_boundary.dart';

import 'portable_primitives_cases.dart' show check, png;

typedef FileIoCase = (String, Future<void> Function());

Future<ThemeProfile> _profile() => PortableThemeCodec.decode(
  File('test/fixtures/theme_studio/harbor-glass.monettheme').readAsBytesSync(),
);

final themeFileBoundaryCases = <FileIoCase>[
  (
    'native picker result is bounded, typed and immutable',
    () async {
      final raw = Uint8List.fromList([1, 2, 3]);
      ThemePickKind? selected;
      final boundary = ThemeFileBoundary(
        read: (kind) async {
          selected = kind;
          return {'status': 'picked', 'bytes': raw};
        },
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      final outcome = await boundary.pick();
      check(
        selected == ThemePickKind.profile && outcome is ThemePicked,
        'wrong pick outcome',
      );
      raw[0] = 99;
      final captured = (outcome as ThemePicked).bytes;
      check(captured.first == 1, 'caller mutated captured bytes');
      try {
        captured[0] = 0;
        throw StateError('mutable bytes');
      } on UnsupportedError {
        /* expected */
      }
    },
  ),
  (
    'background picker independently enforces cap and never treats malformed platform result as bytes',
    () async {
      ThemePickKind? selected;
      final boundary = ThemeFileBoundary(
        read: (kind) async {
          selected = kind;
          return {'status': 'picked', 'bytes': Uint8List(8 * 1024 * 1024 + 1)};
        },
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      check(
        await boundary.pick(kind: ThemePickKind.background)
                is ThemePickTooLarge &&
            selected == ThemePickKind.background,
        'background cap missed',
      );
      final local = ThemeFileBoundary(
        read: (_) async => {
          'status': 'picked',
          'bytes': Uint8List(4 * 1024 * 1024 + 1),
        },
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      check(
        await local.pick(kind: ThemePickKind.background) is ThemePicked &&
            await local.pick(kind: ThemePickKind.profile) is ThemePickTooLarge,
        'local photo cap must not affect the independent v3 transport cap',
      );
      for (final raw in [
        null,
        {'status': 'picked'},
        {
          'status': 'picked',
          'bytes': [1, 2],
        },
        {'status': 'picked', 'bytes': Uint8List(0)},
        {'status': 'private-secret'},
      ]) {
        final invalid = ThemeFileBoundary(
          read: (_) async => raw,
          write: (_, _, _) async => const ThemeExportFailed(),
        );
        check(
          await invalid.pick() is ThemePickFailed,
          'malformed public result accepted',
        );
      }
    },
  ),
  (
    'sound picker uses its own cap; v3 envelope expands local transport only',
    () async {
      ThemePickKind? selected;
      final boundary = ThemeFileBoundary(
        read: (kind) async {
          selected = kind;
          return {'status': 'picked', 'bytes': Uint8List(512 * 1024 + 1)};
        },
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      check(
        ThemePickKind.profile.limit == 4 * 1024 * 1024 &&
            ThemePickKind.sound.limit == 512 * 1024,
        'wrong independent caps',
      );
      check(
        await boundary.pick(kind: ThemePickKind.sound) is ThemePickTooLarge &&
            selected == ThemePickKind.sound,
        'sound source cap missed',
      );
      check(
        await boundary.pick(kind: ThemePickKind.profile) is ThemePicked,
        'sound cap affected profile transport',
      );
      final exact = ThemeFileBoundary(
        read: (_) async => {'status': 'picked', 'bytes': Uint8List(512 * 1024)},
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      check(
        await exact.pick(kind: ThemePickKind.sound) is ThemePicked,
        'exact sound cap rejected',
      );
    },
  ),
  (
    'cancel/unavailable/tooLarge/busy/failure are distinct, never auto-pick or reveal provider error',
    () async {
      final outcomes = <String, Type>{
        'cancelled': ThemePickCancelled,
        'unavailable': ThemePickUnavailable,
        'tooLarge': ThemePickTooLarge,
        'busy': ThemePickFailed,
        'failed': ThemePickFailed,
      };
      for (final entry in outcomes.entries) {
        var calls = 0;
        final boundary = ThemeFileBoundary(
          read: (_) async {
            calls++;
            return {'status': entry.key};
          },
          write: (_, _, _) async => const ThemeExportFailed(),
        );
        check(
          (await boundary.pick()).runtimeType == entry.value && calls == 1,
          'picker outcome mismatch',
        );
      }
      final boundary = ThemeFileBoundary(
        read: (_) async => throw StateError('private-secret'),
        write: (_, _, _) async => const ThemeExportFailed(),
      );
      check(
        await boundary.pick() is ThemePickFailed,
        'raw provider exception leaked',
      );
    },
  ),
  (
    'explicit export target writes only validated portable bytes with a safe generated name',
    () async {
      final profile = (await _profile()).copyWith(
        name: 'Моя тема private-secret',
      );
      for (final target in ThemeExportTarget.values) {
        var calls = 0;
        final boundary = ThemeFileBoundary(
          read: (_) async => throw StateError('unexpected picker'),
          write: (selected, name, data) async {
            calls++;
            check(selected == target, 'changed export target');
            check(
              RegExp(
                    r'^monetbox-theme-[0-9a-f]{12}\.monettheme$',
                  ).hasMatch(name) &&
                  !name.contains('private-secret'),
              'unsafe generated name',
            );
            check(
              await PortableThemeCodec.decode(data) == profile,
              'export changed or bypassed profile codec',
            );
            return const ThemeExportCancelled();
          },
        );
        check(
          await boundary.export(profile, target) is ThemeExportCancelled &&
              calls == 1,
          'export fallback or inaccurate outcome',
        );
      }
    },
  ),
  (
    'invalid typed profile never reaches writer, failure stays sanitized',
    () async {
      final profile = (await _profile()).copyWith(name: 'Cafe\u0301');
      var called = false;
      final boundary = ThemeFileBoundary(
        read: (_) async => const {},
        write: (_, _, _) async {
          called = true;
          throw StateError('private-secret');
        },
      );
      final outcome = await boundary.export(profile, ThemeExportTarget.share);
      check(
        outcome is ThemeExportInvalid &&
            outcome.code == ThemeFormatCode.invalidText &&
            !called,
        'invalid profile exported',
      );
      check(
        await boundary.export(await _profile(), ThemeExportTarget.share)
                is ThemeExportFailed &&
            called,
        'provider error leaked',
      );
    },
  ),
  (
    'background helper constructs a verified canonical PNG descriptor and returns verified bytes only',
    () async {
      final raw = png(color: 6, splitIdat: true);
      final descriptor = await PortableThemeCodec.decodeBackground(raw);
      check(
        descriptor.width == 2 &&
            descriptor.height == 2 &&
            descriptor.bytes == raw.length,
        'descriptor not accurate',
      );
      final verified = await PortableThemeCodec.verifiedBackgroundBytes(
        descriptor,
      );
      check(
        verified.length == raw.length &&
            [
              for (var i = 0; i < raw.length; i++) raw[i] == verified[i],
            ].every((v) => v),
        'verified data mismatch',
      );
      for (final bad in [
        Uint8List.fromList([...raw, 0]),
        Uint8List(524289),
      ]) {
        try {
          await PortableThemeCodec.decodeBackground(bad);
          throw StateError('bad image accepted');
        } on ThemeFormatException {
          /* expected */
        }
      }
      final bad = ThemeBackground(
        mimeType: descriptor.mimeType,
        bytes: descriptor.bytes,
        sha256: '0' * 64,
        width: descriptor.width,
        height: descriptor.height,
        data: descriptor.data,
      );
      try {
        await PortableThemeCodec.verifiedBackgroundBytes(bad);
        throw StateError('bad descriptor accepted');
      } on ThemeFormatException {
        /* expected */
      }
    },
  ),
];

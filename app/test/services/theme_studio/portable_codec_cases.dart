import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';

import 'portable_primitives_cases.dart' show check, bytes;

typedef PortableAsyncCase = (String, Future<void> Function());

Uint8List _fixture(String name) =>
    File('test/fixtures/theme_studio/$name.monettheme').readAsBytesSync();
Map<String, dynamic> _fixtureJson([String name = 'harbor-glass']) =>
    jsonDecode(utf8.decode(_fixture(name))) as Map<String, dynamic>;
Uint8List _json(Map<String, dynamic> value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));
Map<String, dynamic> _lightBackground(Map<String, dynamic> value) =>
    value['variants']['light']['background'] as Map<String, dynamic>;

Future<void> _rejects(
  Future<Object?> Function() operation, {
  ThemeFormatCode? code,
}) async {
  try {
    await operation();
  } on ThemeFormatException catch (error) {
    check(
      code == null || code == error.code,
      'expected $code, got ${error.code}',
    );
    check(
      !error.toString().contains('private-secret'),
      'raw input leaked from codec',
    );
    return;
  }
  throw StateError('Expected sanitized codec rejection');
}

final List<PortableAsyncCase> portableCodecCases = [
  (
    'published Harbor Glass exact fixture decodes and deterministic re-export round trips',
    () async {
      final source = _fixture('harbor-glass');
      check(
        source.length == 3055 &&
            sha256.convert(source).toString() ==
                '1e97baadd4c81f24f1a25e00a614afaa7293eae2639773721e5bde9b56d343a5',
        'published fixture bytes changed',
      );
      final profile = await PortableThemeCodec.decode(source);
      check(profile.name == 'Harbor Glass', 'name mismatch');
      check(
        profile.appearance.cornerRadiusDp == 26 &&
            profile.appearance.font == ThemeFont.onest,
        'appearance mismatch',
      );
      check(
        profile.light.seed == 0x176c78 &&
            profile.dark.seed == 0x86d4de &&
            profile.amoled?.roles['surface'] == 0,
        'variant mismatch',
      );
      final first = await PortableThemeCodec.encode(profile);
      final second = await PortableThemeCodec.encode(profile);
      check(
        base64Encode(first) == base64Encode(second),
        'non-deterministic export',
      );
      final reordered = profile.copyWith(
        light: profile.light.copyWith(
          roles: Map.fromEntries(profile.light.roles.entries.toList().reversed),
        ),
      );
      check(
        base64Encode(await PortableThemeCodec.encode(reordered)) ==
            base64Encode(first),
        'role insertion order changed canonical export',
      );
      check(
        await PortableThemeCodec.decode(first) == profile,
        'round trip mismatch',
      );
    },
  ),
  (
    'reference-accepted tiny RGB/RGBA themes with backdrop survive byte validation and export',
    () async {
      final profile = await PortableThemeCodec.decode(
        _fixture('harbor-glass-background'),
      );
      check(profile.appearance.backdropOpacityPermille == 120, 'backdrop lost');
      check(
        profile.light.background?.width == 2 &&
            profile.dark.background?.height == 2,
        'background dimensions lost',
      );
      check(profile.amoled?.background == null, 'AMOLED image');
      final redecoded = await PortableThemeCodec.decode(
        await PortableThemeCodec.encode(profile),
      );
      check(redecoded == profile, 'background round trip mismatch');
    },
  ),
  (
    'decode captures immutable byte snapshot before async work',
    () async {
      final source = _fixture('harbor-glass');
      final result = PortableThemeCodec.decode(source);
      source.fillRange(0, source.length, 0);
      check(
        (await result).name == 'Harbor Glass',
        'caller mutated staged bytes',
      );
    },
  ),
  (
    'codec rejects raw duplicate keys, unknown fields, wrong format/version, noninteger before model coercion',
    () async {
      final raw = utf8.decode(_fixture('harbor-glass'));
      for (final text in [
        raw.replaceFirst(
          '"schemaVersion": 1',
          '"schemaVersion": 1, "schema\\u0056ersion": 1',
        ),
        raw.replaceFirst('"schemaVersion": 1', '"schemaVersion": 1.0'),
        raw.replaceFirst('"schemaVersion": 1', '"schemaVersion": 999'),
        raw.replaceFirst(
          '"format": "monetbox.theme"',
          '"format": "private-secret"',
        ),
        raw.replaceFirst(
          '"name": "Harbor Glass"',
          '"name": "Harbor Glass", "vpn": {}',
        ),
      ]) {
        await _rejects(() => PortableThemeCodec.decode(bytes(text)));
      }
      await _rejects(
        () => PortableThemeCodec.decode(Uint8List(1600001)),
        code: ThemeFormatCode.tooLarge,
      );
    },
  ),
  (
    'codec rejects non-NFC/private/control text rather than rewriting name',
    () async {
      for (final name in [
        'Cafe\u0301',
        'x\ue000',
        'x\u0378',
        'x\u200d',
        'https://private-secret',
        'x\u00a0',
      ]) {
        final json = _fixtureJson()..['name'] = name;
        await _rejects(
          () => PortableThemeCodec.decode(_json(json)),
          code: ThemeFormatCode.invalidText,
        );
      }
      final structurallyValid = ThemeProfile.fromJson(
        _fixtureJson()..['name'] = 'Cafe\u0301',
      );
      await _rejects(
        () => PortableThemeCodec.encode(structurallyValid),
        code: ThemeFormatCode.invalidText,
      );
    },
  ),
  (
    'codec rejects hash/actual dimensions mismatch and noncanonical base64 on decode and encode',
    () async {
      for (final (field, value) in [
        ('sha256', '0' * 64),
        ('width', 3),
        ('height', 3),
      ]) {
        final json = _fixtureJson('harbor-glass-background');
        _lightBackground(json)[field] = value;
        await _rejects(
          () => PortableThemeCodec.decode(_json(json)),
          code: ThemeFormatCode.integrityMismatch,
        );
        final profile = ThemeProfile.fromJson(json);
        await _rejects(
          () => PortableThemeCodec.encode(profile),
          code: ThemeFormatCode.integrityMismatch,
        );
      }
      final json = _fixtureJson('harbor-glass-background');
      final background = _lightBackground(json);
      final encoded = background['data'] as String;
      final pads = encoded.endsWith('==')
          ? 2
          : encoded.endsWith('=')
          ? 1
          : 0;
      check(
        pads > 0,
        'chosen fixture must have nontrivial base64 padding bits',
      );
      const alphabet =
          'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
      final at = encoded.length - pads - 1;
      final changed =
          encoded.substring(0, at) +
          alphabet[alphabet.indexOf(encoded[at]) ^ 1] +
          encoded.substring(at + 1);
      background['data'] = changed;
      await _rejects(
        () => PortableThemeCodec.decode(_json(json)),
        code: ThemeFormatCode.integrityMismatch,
      );
    },
  ),
  (
    'even well-hashed length-matching malformed media is rejected by the PNG gate',
    () async {
      final json = _fixtureJson('harbor-glass-background');
      final background = _lightBackground(json);
      final raw = Uint8List.fromList([
        ...base64Decode(background['data'] as String),
        0,
      ]);
      background['data'] = base64Encode(raw);
      background['bytes'] = raw.length;
      background['sha256'] = sha256.convert(raw).toString();
      await _rejects(
        () => PortableThemeCodec.decode(_json(json)),
        code: ThemeFormatCode.invalidPng,
      );
      await _rejects(
        () => PortableThemeCodec.encode(ThemeProfile.fromJson(json)),
        code: ThemeFormatCode.invalidPng,
      );
    },
  ),
  (
    'codec includes structural color/variant constraints, no unsafe partial import',
    () async {
      final incomplete = _fixtureJson();
      (incomplete['variants']['light']['roles'] as Map).remove('onPrimary');
      await _rejects(
        () => PortableThemeCodec.decode(_json(incomplete)),
        code: ThemeFormatCode.invalidProfile,
      );
      final dynamicOverrides = _fixtureJson();
      dynamicOverrides['variants']['light']['source'] = 'device';
      await _rejects(
        () => PortableThemeCodec.decode(_json(dynamicOverrides)),
        code: ThemeFormatCode.invalidProfile,
      );
      final nonBlack = _fixtureJson();
      nonBlack['variants']['amoled']['roles']['surface'] = '#111111';
      await _rejects(
        () => PortableThemeCodec.decode(_json(nonBlack)),
        code: ThemeFormatCode.invalidProfile,
      );
    },
  ),
  (
    'local v2 fixture keeps localized aliases, shape and motion plus backgrounds without downgrade',
    () async {
      final profile = await PortableThemeCodec.decode(
        _fixture('harbor-glass-studio-v2'),
      );
      check(profile.wireSchemaVersion == 2, 'v2 lost');
      final personal = profile.personalization;
      check(
        personal.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.en) ==
                'My home' &&
            personal.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.ru) ==
                'Мой экран' &&
            personal.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.zh) ==
                '我的首页',
        'localized labels lost',
      );
      check(
        personal.components[ThemeComponentId.hero]?.cookieLobes == 10 &&
            personal.components[ThemeComponentId.card]?.shapeFamily ==
                ThemeShapeFamily.soft,
        'shape fields lost',
      );
      check(
        personal.motion[ThemeMotionGroup.press]?.durationPermille == 750 &&
            personal.motion[ThemeMotionGroup.refresh]?.enabled == false,
        'motion fields lost',
      );
      check(
        profile.light.background?.width == 2 &&
            profile.appearance.backdropOpacityPermille == 120,
        'background lost',
      );
      final exported = await PortableThemeCodec.encode(profile);
      check(
        await PortableThemeCodec.decode(exported) == profile,
        'v2 re-export mismatch',
      );
      final cleared = profile.copyWith(
        personalization: ThemePersonalization.empty,
      );
      check(
        (await PortableThemeCodec.decode(
              await PortableThemeCodec.encode(cleared),
            )).wireSchemaVersion ==
            2,
        'silent downgrade',
      );
      try {
        profile.exportLegacyV1(acceptPersonalizationLoss: false);
        throw StateError('silent loss permitted');
      } on ThemeProfileFormatException {
        /* Expected */
      }
      final legacy = profile.exportLegacyV1(acceptPersonalizationLoss: true);
      check(
        (await PortableThemeCodec.decode(
              await PortableThemeCodec.encode(legacy),
            )).wireSchemaVersion ==
            1,
        'explicit v1 export failed',
      );
    },
  ),
  (
    'v2 labels use strict NFC and Unicode checks in every supported language, on import and export',
    () async {
      for (final (locale, alias) in [
        ('en', 'Cafe\u0301'),
        ('ru', 'Е\u0308лка'),
        ('zh', '主题\ue000'),
        ('en', 'a\u0378'),
      ]) {
        final raw = _fixtureJson('harbor-glass-studio-v2');
        raw['personalization']['labels']['nav.home'][locale] = alias;
        await _rejects(
          () => PortableThemeCodec.decode(_json(raw)),
          code: ThemeFormatCode.invalidText,
        );
      }
      final raw = _fixtureJson('harbor-glass-studio-v2');
      raw['personalization']['labels']['nav.home']['ru'] = 'Е\u0308лка';
      await _rejects(
        () => PortableThemeCodec.encode(ThemeProfile.fromJson(raw)),
        code: ThemeFormatCode.invalidText,
      );
    },
  ),
  (
    'v2 unknown ids/locales/field overrides and v1 unexpected extensions are rejected',
    () async {
      final bad = <Map<String, dynamic>>[];
      bad.add(
        _fixtureJson('harbor-glass-studio-v2')..remove('personalization'),
      );
      bad.add(_fixtureJson('harbor-glass-studio-v2')..['schemaVersion'] = 1);
      for (final (group, id, value) in [
        ('labels', 'status.connected', {'en': 'private-secret'}),
        ('labels', 'nav.home', {'ja': 'ホーム'}),
        ('labels', 'nav.home', {'en': 'x' * 21}),
        ('components', 'card', {'minRowHeightDp': 48}),
        ('components', 'hero', {'cookieLobes': 11}),
        ('motion', 'press', {'durationPermille': -1}),
        ('motion', 'unknown', {'enabled': true}),
      ]) {
        final raw = _fixtureJson('harbor-glass-studio-v2');
        raw['personalization'][group][id] = value;
        bad.add(raw);
      }
      for (final raw in bad) {
        await _rejects(
          () => PortableThemeCodec.decode(_json(raw)),
          code: ThemeFormatCode.invalidProfile,
        );
      }
      final unknown = _fixtureJson('harbor-glass-studio-v2')
        ..['schemaVersion'] = 4;
      await _rejects(
        () => PortableThemeCodec.decode(_json(unknown)),
        code: ThemeFormatCode.unsupportedVersion,
      );
    },
  ),
];

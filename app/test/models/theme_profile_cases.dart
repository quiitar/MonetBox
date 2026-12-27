// Pure Dart test cases, also invoked by theme_profile_test.dart under Flutter.
import 'dart:convert';
import 'dart:io';

import 'package:lxbox/models/theme_profile.dart';

Map<String, Object?> fixture() =>
    (jsonDecode(
              File(
                'test/fixtures/theme_studio/harbor-glass.monettheme',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>();

Map<String, Object?> object(Object? value) =>
    (value as Map).cast<String, Object?>();

Map<String, Object?> variant(Map<String, Object?> input, String mode) =>
    object(object(input['variants'])[mode]);

void check(bool condition, String label) {
  if (!condition) throw StateError(label);
}

void rejects(void Function() operation, String label) {
  try {
    operation();
  } on FormatException {
    return;
  }
  throw StateError('Expected rejection: $label');
}

Map<String, Object?> background() => {
  // Structural descriptor only. Byte/PNG/hash integrity belongs to the codec.
  'mimeType': 'image/png',
  'bytes': 3,
  'sha256': 'a' * 64,
  'width': 1,
  'height': 1,
  'data': 'AAAA',
};

final modelCases = <String, void Function()>{
  'Harbor Glass exact structural round trip and immutable copy': () {
    final raw = fixture();
    final first = ThemeProfile.fromJson(raw);
    check(first.name == 'Harbor Glass', 'name');
    check(first.appearance.hero == ThemeHero.cookie, 'hero');
    check(first.light.seed == 0x176C78, 'packed RGB seed');
    check(first.amoled!.roles['surface'] == 0, 'AMOLED black');
    check(
      jsonEncode(first.toJson()) == jsonEncode(raw),
      'exact wire roundtrip',
    );
    check(ThemeProfile.fromJson(first.toJson()) == first, 'value equality');
    check(
      ThemeProfile.fromJson(first.toJson()).hashCode == first.hashCode,
      'hash equality',
    );
    object(variant(raw, 'light')['roles'])['primary'] = '#ABCDEF';
    check(first.light.roles['primary'] != 0xabcdef, 'defensive map copy');
    try {
      first.light.roles['primary'] = 0;
      throw StateError('roles map was mutable');
    } on UnsupportedError {
      // Expected immutable view.
    }
    final renamed = first.copyWith(name: 'My Harbor');
    check(
      renamed.name == 'My Harbor' && first.name == 'Harbor Glass',
      'copyWith',
    );
    check(
      first.copyWith(clearAmoled: true).amoled == null,
      'clear optional variant',
    );
  },
  'legacy defaults match precise appearance wire and all inclusive limits': () {
    final defaults = ThemeAppearance.legacy;
    check(
      defaults == ThemeAppearance.fromJson(defaults.toJson()),
      'legacy roundtrip',
    );
    check(
      defaults.cornerRadiusDp == 28 && defaults.spacingDp == 12,
      'legacy spacing',
    );
    check(
      defaults.motion == ThemeMotion.normal && defaults.font == ThemeFont.onest,
      'legacy motion/font',
    );
    check(
      defaults.cardOpacityPermille == 1000 &&
          defaults.backdropOpacityPermille == 0,
      'legacy opacity',
    );
    final compact = defaults.copyWith(
      cornerRadiusDp: 16,
      spacingDp: 8,
      density: ThemeDensity.compact,
      cardOpacityPermille: 900,
      backdropOpacityPermille: 180,
      dock: ThemeDock.compactIndicator,
      motion: ThemeMotion.off,
    );
    check(
      compact == ThemeAppearance.fromJson(compact.toJson()),
      'min appearance',
    );
    check(
      defaults.copyWith(cornerRadiusDp: 32, spacingDp: 24).spacingDp == 24,
      'max spacing',
    );
    for (final entry in <String, Object?>{
      'cornerRadiusDp': 33,
      'spacingDp': 7,
      'cardOpacityPermille': 899,
      'backdropOpacityPermille': 181,
      'font': 'download',
      'motion': true,
      'density': 'tiny',
      'dock': 'matte_pill',
    }.entries) {
      rejects(
        () => ThemeAppearance.fromJson({
          ...defaults.toJson(),
          entry.key: entry.value,
        }),
        entry.key,
      );
    }
    rejects(() => defaults.copyWith(cornerRadiusDp: -1), 'constructor path');
  },
  'reject unknown fields and wrong structure on every level': () {
    for (final raw in [
      {...fixture(), 'format': 'other'},
      {...fixture(), 'schemaVersion': 1.0},
      {...fixture(), 'schemaVersion': 2},
      {...fixture(), 'id': 'remote'},
      {...fixture(), 'name': ' path/secret '},
      {...fixture(), 'name': 'a\u202eB'},
      {
        ...fixture(),
        'variants': {'light': variant(fixture(), 'light')},
      },
      {
        ...fixture(),
        'appearance': {...ThemeAppearance.legacy.toJson(), 'script': 'x'},
      },
    ]) {
      rejects(() => ThemeProfile.fromJson(raw), 'envelope');
    }
    final raw = fixture();
    variant(raw, 'dark')['url'] = 'https://invalid';
    rejects(() => ThemeProfile.fromJson(raw), 'unknown variant field');
    final raw2 = fixture();
    object(raw2['variants']).remove('amoled');
    check(
      ThemeProfile.fromJson(raw2).amoled == null,
      'missing optional amoled',
    );
  },
  'role groups and WCAG contrast reject incomplete, low contrast or device overrides':
      () {
        final raw = fixture();
        final role = object(variant(raw, 'light')['roles']);
        role.remove('onPrimary');
        rejects(() => ThemeProfile.fromJson(raw), 'incomplete pair');
        final low = fixture();
        object(variant(low, 'light')['roles'])['onPrimary'] = '#00545D';
        rejects(() => ThemeProfile.fromJson(low), 'pair contrast');
        final danger = fixture();
        object(variant(danger, 'dark')['roles'])['error'] = '#FF0000';
        rejects(() => ThemeProfile.fromJson(danger), 'status override');
        final device = fixture();
        variant(device, 'light')['source'] = 'device';
        rejects(() => ThemeProfile.fromJson(device), 'device explicit roles');
        rejects(
          () => ThemeVariant.fromJson({'source': 'seed', 'seed': '#abcd00'}),
          'noncanonical seed',
        );
        rejects(
          () => ThemeVariant.fromJson({
            'source': 'seed',
            'seed': '#FFFFFF',
            'roles': {},
          }),
          'empty supplied roles',
        );
        final black = fixture();
        object(variant(black, 'amoled')['roles'])['surface'] = '#101010';
        rejects(() => ThemeProfile.fromJson(black), 'true black');
      },
  'optional background descriptor bounds; reject background for AMOLED': () {
    final raw = fixture();
    variant(raw, 'dark')['background'] = background();
    final candidate = ThemeProfile.fromJson(raw);
    check(candidate.dark.background!.data == 'AAAA', 'descriptor retained');
    check(
      candidate.dark.copyWith(clearBackground: true).background == null,
      'clear descriptor',
    );
    rejects(
      () => ThemeBackground.fromJson({...background(), 'data': 'AAA\n'}),
      'newline',
    );
    final bad = fixture();
    variant(bad, 'amoled')['background'] = background();
    rejects(() => ThemeProfile.fromJson(bad), 'AMOLED backdrop');
    for (final entry in <String, Object?>{
      'mimeType': 'image/svg+xml',
      'sha256': 'F' * 64,
      'width': 1601,
      'bytes': 524289,
      'height': true,
      'data': 'https://example',
      'url': 'http://example',
      'data2': 'AAAA',
    }.entries) {
      rejects(
        () =>
            ThemeBackground.fromJson({...background(), entry.key: entry.value}),
        entry.key,
      );
    }
  },
};

void main() {
  var failures = 0;
  for (final item in modelCases.entries) {
    try {
      item.value();
      stdout.writeln('PASS ${item.key}');
    } catch (error) {
      failures++;
      stderr.writeln('FAIL ${item.key}: $error');
    }
  }
  if (failures != 0) exitCode = 1;
}

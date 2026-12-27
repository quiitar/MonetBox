import 'dart:convert';
import 'dart:io';

import 'package:lxbox/models/theme_profile.dart';

import 'theme_profile_cases.dart' show fixture, check, rejects;

Map<String, Object?> v2Fixture() => {
  ...fixture(),
  'schemaVersion': 2,
  'personalization': <String, Object?>{
    'labels': {
      'nav.home': {'en': 'My home', 'ru': 'Мой экран', 'zh': '我的首页'},
      'home.connectAlias': {'en': 'Go online'},
    },
    'components': {
      'card': {'shapeFamily': 'soft', 'cornerRadiusDp': 32, 'paddingDp': 18},
      'island': {'seamDp': 8, 'minRowHeightDp': 48},
      'dockIndicator': {'cornerRadiusDp': 14},
      'hero': {
        'idleShape': 'rounded',
        'connectedShape': 'cookie',
        'cookieLobes': 10,
        'cookieAmplitudePermille': 60,
      },
    },
    'motion': {
      'press': {
        'enabled': true,
        'durationPermille': 750,
        'intensityPermille': 800,
        'spatialStyle': 'settle',
      },
      'refresh': {'enabled': false},
    },
  },
};

Map<String, Object?> v2With(String group, Object? replacement) {
  final value = v2Fixture();
  final p = (value['personalization'] as Map<String, Object?>);
  p[group] = replacement;
  return value;
}

final personalizationCases = <String, void Function()>{
  'v1 exact portable contract remains unchanged; v2 explicit round trip': () {
    final original = fixture();
    final legacy = ThemeProfile.fromJson(original);
    check(
      legacy.wireSchemaVersion == 1 && legacy.personalization.isEmpty,
      'v1 defaults',
    );
    check(jsonEncode(legacy.toJson()) == jsonEncode(original), 'v1 unchanged');
    rejects(
      () => ThemeProfile.fromJson({
        ...original,
        'personalization': ThemePersonalization.empty.toJson(),
      }),
      'v1 personalized',
    );
    rejects(
      () => ThemeProfile.fromJson({...original, 'schemaVersion': 2}),
      'missing v2 object',
    );
    rejects(
      () => ThemeProfile.fromJson({...original, 'schemaVersion': 3}),
      'unknown version',
    );
    final source = v2Fixture();
    final typed = ThemeProfile.fromJson(source);
    check(typed.wireSchemaVersion == 2, 'v2 version');
    check(jsonEncode(typed.toJson()) == jsonEncode(source), 'v2 exact');
    check(ThemeProfile.fromJson(typed.toJson()) == typed, 'v2 equality');
    check(
      ThemeProfile.fromJson(typed.toJson()).hashCode == typed.hashCode,
      'v2 hash',
    );
  },
  'version promotes explicitly, resets preserve schema, downgrade requires opt-in':
      () {
        final legacy = ThemeProfile.fromJson(fixture());
        final custom = legacy.personalization.withLabel(
          ThemeLabelId.navHome,
          ThemeLabelLocale.ru,
          'Мой экран',
        );
        final promoted = legacy.copyWith(personalization: custom);
        check(
          promoted.wireSchemaVersion == 2 && legacy.wireSchemaVersion == 1,
          'auto promotion',
        );
        final reset = promoted.copyWith(
          personalization: ThemePersonalization.empty,
        );
        check(
          reset.wireSchemaVersion == 2 && reset.personalization.isEmpty,
          'no silent downgrade',
        );
        rejects(
          () => promoted.exportLegacyV1(acceptPersonalizationLoss: false),
          'explicit loss',
        );
        final downgraded = promoted.exportLegacyV1(
          acceptPersonalizationLoss: true,
        );
        check(
          downgraded.wireSchemaVersion == 1 &&
              downgraded.personalization.isEmpty,
          'explicit v1',
        );
        check(
          jsonEncode(downgraded.toJson()) == jsonEncode(legacy.toJson()),
          'only overrides stripped',
        );
      },
  'allowlisted localized labels are immutable and reset one field at a time':
      () {
        final source = v2Fixture();
        final p = ThemeProfile.fromJson(source).personalization;
        check(
          p.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.en) ==
              'My home',
          'en label',
        );
        check(
          p.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.zh) == '我的首页',
          'zh label',
        );
        check(
          p.labelOverride(ThemeLabelId.homeConnectAlias, ThemeLabelLocale.ru) ==
              null,
          'missing locale canonical',
        );
        check(
          ThemeLabelId.homeConnectAlias.requiresVisibleCanonical,
          'action alias canonical',
        );
        check(!ThemeLabelId.navHome.requiresVisibleCanonical, 'nav caption');
        final reset = p.withLabel(
          ThemeLabelId.navHome,
          ThemeLabelLocale.zh,
          null,
        );
        check(
          reset.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.zh) ==
              null,
          'reset zh',
        );
        check(
          reset.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.en) ==
              'My home',
          'en retained',
        );
        check(
          p.labelOverride(ThemeLabelId.navHome, ThemeLabelLocale.zh) == '我的首页',
          'source retained',
        );
        try {
          p.labels[ThemeLabelId.navHome]![ThemeLabelLocale.en] = 'edited';
          throw StateError('mutable nested map');
        } on UnsupportedError {
          // Expected.
        }
        for (final invalid in [
          {
            'status.connected': {'en': 'Fake'},
          },
          {
            'nav.home': {'jp': 'X'},
          },
          {
            'nav.home': {'ru': 'a' * 21},
          },
          {
            'home.connectAlias': {'en': 'a' * 33},
          },
          {
            'nav.home': {'en': ' '},
          },
          {
            'nav.home': {'en': 'https://example'},
          },
          {
            'nav.home': {'en': 'X\u202eY'},
          },
          {'nav.home': {}},
          {
            'vpn.consent': {'en': 'fake'},
          },
        ]) {
          rejects(
            () => ThemeProfile.fromJson(v2With('labels', invalid)),
            'invalid label',
          );
        }
      },
  'component targets and geometry bounds forbid arbitrary fields and spoofing':
      () {
        final p = ThemeProfile.fromJson(v2Fixture()).personalization;
        final hero = p.components[ThemeComponentId.hero]!;
        check(
          hero.cookieLobes == 10 && hero.idleShape == ThemeHero.rounded,
          'hero shape',
        );
        final reset = p.resetComponentField(
          ThemeComponentId.hero,
          ThemeComponentField.cookieLobes,
        );
        check(
          reset.components[ThemeComponentId.hero]!.cookieLobes == null,
          'one field reset',
        );
        check(
          reset.components[ThemeComponentId.hero]!.idleShape ==
              ThemeHero.rounded,
          'other fields retained',
        );
        check(
          p
                  .withComponent(ThemeComponentId.hero, null)
                  .components[ThemeComponentId.hero] ==
              null,
          'component reset',
        );
        for (final invalid in [
          {
            'root': {'cornerRadiusDp': 22},
          },
          {
            'card': {'cornerRadiusDp': 33},
          },
          {
            'card': {'cornerRadiusDp': 12},
          },
          {
            'card': {'idleShape': 'rounded'},
          },
          {
            'nodeRow': {'minRowHeightDp': 47},
          },
          {
            'island': {'seamDp': 13},
          },
          {
            'dockIndicator': {'cornerRadiusDp': 17},
          },
          {
            'hero': {'cookieLobes': 11},
          },
          {
            'hero': {'cookieAmplitudePermille': 61},
          },
          {
            'hero': {'shapePath': 'M1 1'},
          },
          {
            'hero': {'connectedShape': 'fake'},
          },
          {
            'sheet': {'paddingDp': 25},
          },
          {'card': {}},
        ]) {
          rejects(
            () => ThemeProfile.fromJson(v2With('components', invalid)),
            'invalid component',
          );
        }
      },
  'motion factors and permitted spatial style; no scripts or repeated loops':
      () {
        final p = ThemeProfile.fromJson(v2Fixture()).personalization;
        check(
          p.motion[ThemeMotionGroup.press]!.durationPermille == 750,
          'duration',
        );
        check(p.motion[ThemeMotionGroup.refresh]!.enabled == false, 'disabled');
        final reset = p.resetMotionField(
          ThemeMotionGroup.press,
          ThemeMotionField.durationPermille,
        );
        check(
          reset.motion[ThemeMotionGroup.press]!.durationPermille == null,
          'one field reset',
        );
        check(
          reset.motion[ThemeMotionGroup.press]!.enabled == true,
          'others retained',
        );
        check(
          p
                  .resetMotionField(
                    ThemeMotionGroup.refresh,
                    ThemeMotionField.enabled,
                  )
                  .motion[ThemeMotionGroup.refresh] ==
              null,
          'empty override removed',
        );
        for (final invalid in [
          {
            'vpnConnect': {'enabled': true},
          },
          {
            'hero': {'durationPermille': 749},
          },
          {
            'hero': {'intensityPermille': 1001},
          },
          {
            'press': {'enabled': 1},
          },
          {
            'refresh': {'spatialStyle': 'spring'},
          },
          {
            'hero': {'repeat': true},
          },
          {
            'nav': {'script': 'run'},
          },
          {
            'expand': {'durationPermille': 0},
          },
          {'nav': {}},
        ]) {
          rejects(
            () => ThemeProfile.fromJson(v2With('motion', invalid)),
            'invalid motion',
          );
        }
      },
  'v2 personalization groups reject unknown/missing/nullable fields': () {
    final raw = v2Fixture();
    (raw['personalization'] as Map<String, Object?>)['unsafe'] = {};
    rejects(() => ThemeProfile.fromJson(raw), 'unknown group');
    final missing = v2Fixture();
    (missing['personalization'] as Map<String, Object?>).remove('motion');
    rejects(() => ThemeProfile.fromJson(missing), 'missing group');
    rejects(() => ThemeProfile.fromJson(v2With('labels', null)), 'null labels');
    rejects(
      () => ThemeProfile.fromJson(
        v2With('motion', {
          'press': {'enabled': null},
        }),
      ),
      'null member',
    );
  },
};

void main() {
  var failures = 0;
  for (final item in personalizationCases.entries) {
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

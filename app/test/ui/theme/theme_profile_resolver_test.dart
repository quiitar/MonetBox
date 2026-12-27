import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/ui/theme/theme_profile_resolver.dart';
import 'package:lxbox/ui/theme/expressive_theme_extension.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../../models/theme_profile_cases.dart'
    show fixture, object, variant, background;
import '../../support/android_tonal_palette_fixture.dart';
import '../../models/theme_personalization_cases.dart' show v2Fixture;

void main() {
  test('Harbor Glass resolves independent accessible profile modes', () {
    final profile = ThemeProfile.fromJson(fixture());
    final light = resolveThemeProfile(profile, brightness: Brightness.light);
    final dark = resolveThemeProfile(profile, brightness: Brightness.dark);
    final black = resolveThemeProfile(
      profile,
      brightness: Brightness.dark,
      amoled: true,
    );
    expect(light.colors.primary, const Color(0xff00545d));
    expect(dark.colors.primary, const Color(0xff8cdbe3));
    expect(black.colors.surface, Colors.black);
    expect(black.colors.surfaceContainerLowest, Colors.black);
    expect(light.appearance, profile.appearance);
    for (final result in [light, dark, black]) {
      expect(() => validateThemePalette(result.colors), returnsNormally);
    }
  });

  test('missing AMOLED derives real black from dark and discards media', () {
    final raw = fixture();
    object(raw['variants']).remove('amoled');
    final result = resolveThemeProfile(
      ThemeProfile.fromJson(raw),
      brightness: Brightness.dark,
      amoled: true,
    );
    expect(result.colors.surface, Colors.black);
    expect(result.colors.surfaceDim, Colors.black);
    expect(result.colors.surfaceContainerLowest, Colors.black);
    expect(result.background, isNull);
  });

  test(
    'seed and device fallback use existing baseline, with no profile mutation',
    () {
      final profile = ThemeProfile.fromJson(fixture()).copyWith(
        light: ThemeVariant(source: ThemeColorSource.seed, seed: 0x176c78),
        dark: ThemeVariant(source: ThemeColorSource.device, seed: 0x86d4de),
      );
      final dark = resolveThemeProfile(profile, brightness: Brightness.dark);
      final light = resolveThemeProfile(profile, brightness: Brightness.light);
      final baseline = expressiveTheme(
        brightness: Brightness.light,
        seed: const Color(0xff176c78),
      ).colorScheme;
      expect(light.colors.primary, baseline.primary);
      expect(light.colors.surface, baseline.surface);
      expect(
        dark.colors.primary,
        expressiveTheme(
          brightness: Brightness.dark,
          seed: const Color(0xff86d4de),
        ).colorScheme.primary,
      );
      final device = resolveThemeProfile(
        profile,
        brightness: Brightness.dark,
        deviceAccent: const Color(0xffA52F5B),
      );
      expect(
        device.colors.primary,
        expressiveTheme(
          brightness: Brightness.dark,
          seed: const Color(0xffA52F5B),
        ).colorScheme.primary,
      );
      expect(profile.dark.seed, 0x86d4de);
    },
  );

  test(
    'valid complete device palettes are retained, invalid ones fall back coherently',
    () {
      final profile = ThemeProfile.fromJson(fixture()).copyWith(
        light: ThemeVariant(source: ThemeColorSource.device, seed: 0x176c78),
        dark: ThemeVariant(source: ThemeColorSource.device, seed: 0x86d4de),
      );
      const accent = Color(0xff51408b);
      final palette = androidTonalPaletteFixture(accent);
      final expected = expressiveTheme(
        brightness: Brightness.dark,
        seed: accent,
        palettes: palette,
      ).colorScheme;
      validateThemePalette(expected);
      final actual = resolveThemeProfile(
        profile,
        brightness: Brightness.dark,
        devicePalettes: palette,
        deviceAccent: accent,
      );
      expect(actual.colors, expected);
      palette['accent1']!.remove('80');
      expect(
        resolveThemeProfile(
          profile,
          brightness: Brightness.dark,
          devicePalettes: palette,
          deviceAccent: accent,
        ).colors.primary,
        expressiveTheme(
          brightness: Brightness.dark,
          seed: accent,
        ).colorScheme.primary,
      );
    },
  );

  test('resolver and runtime report the same conservative opacity limits', () {
    final raw = fixture();
    variant(raw, 'light')['roles'] = {
      for (final role in ThemeColorRoles.surfaces) role: '#FFFFFF',
      'onSurface': '#111111',
      'onSurfaceVariant': '#333333',
      'outline': '#595959',
      'primary': '#767676',
      'onPrimary': '#FFFFFF',
    };
    final candidate = ThemeProfile.fromJson(raw);
    expect(
      () => resolveThemeProfile(candidate, brightness: Brightness.light),
      returnsNormally,
    );
    final profile = candidate.copyWith(
      appearance: candidate.appearance.copyWith(
        cardOpacityPermille: 1000,
        backdropOpacityPermille: 180,
      ),
      light: candidate.light.copyWith(
        background: ThemeBackground.fromJson(background()),
      ),
    );
    for (final cardOpacity in [1000, 900]) {
      final draft = profile.copyWith(
        appearance: profile.appearance.copyWith(
          cardOpacityPermille: cardOpacity,
        ),
      );
      final result = resolveThemeProfile(draft, brightness: Brightness.light);
      final theme = expressiveTheme(
        brightness: Brightness.light,
        resolved: result,
      );
      final runtime = theme.extension<ExpressiveThemeExtension>()!;
      expect(result.appearance, draft.appearance);
      expect(result.background, draft.light.background);
      expect(result.backdropLimited, isTrue);
      expect(result.composition.effectiveBackdropOpacityPermille, 0);
      expect(result.composition.cardOpacityLimited, cardOpacity < 1000);
      expect(result.composition.effectiveCardOpacityPermille, 1000);
      expect(runtime.compositionFor(theme.colorScheme), result.composition);
      expect(runtime.safeBackdropOpacity(theme.colorScheme), 0);
      for (final role in [
        theme.colorScheme.surfaceContainerLowest,
        theme.colorScheme.surfaceContainerLow,
        theme.colorScheme.surfaceContainer,
        theme.colorScheme.surfaceContainerHigh,
        theme.colorScheme.surfaceContainerHighest,
      ]) {
        expect(runtime.cardSurface(theme.colorScheme, role), role);
      }
    }
  });

  test(
    'true black AMOLED discloses suppression without changing the profile',
    () {
      final original = ThemeProfile.fromJson(fixture());
      final profile = original.copyWith(
        appearance: original.appearance.copyWith(backdropOpacityPermille: 180),
        dark: original.dark.copyWith(
          background: ThemeBackground.fromJson(background()),
        ),
      );
      final result = resolveThemeProfile(
        profile,
        brightness: Brightness.dark,
        amoled: true,
      );
      final theme = expressiveTheme(
        brightness: Brightness.dark,
        amoled: true,
        resolved: result,
      );
      final runtime = theme.extension<ExpressiveThemeExtension>()!;
      expect(result.appearance.backdropOpacityPermille, 180);
      expect(result.background, isNull);
      expect(result.colors.surface, Colors.black);
      expect(result.backdropLimited, isTrue);
      expect(result.composition.effectiveBackdropOpacityPermille, 0);
      expect(runtime.compositionFor(theme.colorScheme), result.composition);
    },
  );

  test('device availability result discloses a portable seed fallback', () {
    final profile = ThemeProfile.fromJson(fixture()).copyWith(
      light: ThemeVariant(source: ThemeColorSource.device, seed: 0x176c78),
    );
    final fallback = resolveThemeProfile(profile, brightness: Brightness.light);
    expect(fallback.devicePaletteUnavailable, isTrue);
    final accent = resolveThemeProfile(
      profile,
      brightness: Brightness.light,
      deviceAccent: const Color(0xff51408b),
    );
    expect(accent.devicePaletteUnavailable, isFalse);
    final transparent = resolveThemeProfile(
      profile,
      brightness: Brightness.light,
      deviceAccent: const Color(0x7f51408b),
    );
    expect(transparent.devicePaletteUnavailable, isTrue);
    expect(
      resolveThemeProfile(
        ThemeProfile.fromJson(fixture()),
        brightness: Brightness.light,
      ).devicePaletteUnavailable,
      isFalse,
    );
  });

  test(
    'resolved v2 preferences retain typed personalization and v1 stays empty',
    () {
      final profile = ThemeProfile.fromJson(v2Fixture());
      final resolved = resolveThemeProfile(
        profile,
        brightness: Brightness.light,
      );
      expect(resolved.personalization, profile.personalization);
      expect(
        resolved.personalization.labelOverride(
          ThemeLabelId.navHome,
          ThemeLabelLocale.zh,
        ),
        '我的首页',
      );
      expect(
        resolveThemeProfile(
          ThemeProfile.fromJson(fixture()),
          brightness: Brightness.light,
        ).personalization.isEmpty,
        isTrue,
      );
    },
  );

  test(
    'a supplied pair may be locally valid but fail fully resolved contrast',
    () {
      final raw = fixture();
      variant(raw, 'light')['roles'] = {
        'primary': '#FFFFFF',
        'onPrimary': '#000000',
      };
      final profile = ThemeProfile.fromJson(raw);
      expect(
        () => resolveThemeProfile(profile, brightness: Brightness.light),
        throwsFormatException,
      );
    },
  );

  test('theme switches are endpoint safe; unlike naive scheme lerp', () {
    final old = resolveThemeProfile(
      ThemeProfile.fromJson(fixture()),
      brightness: Brightness.light,
    );
    final next = resolveThemeProfile(
      ThemeProfile.fromJson(fixture()),
      brightness: Brightness.dark,
    );
    final midpoint = ColorScheme.lerp(old.colors, next.colors, .5);
    expect(
      themeContrastRatio(old.colors.surface, old.colors.onSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      themeContrastRatio(next.colors.surface, next.colors.onSurface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      themeContrastRatio(midpoint.surface, midpoint.onSurface),
      lessThan(4.5),
    );
  });

  test(
    'actual blended backing must retain contrast and never blend foreground',
    () {
      final solid = composeThemeCardSurface(
        card: Colors.white,
        backing: Colors.black,
        opacityPermille: 900,
        foregrounds: [Colors.black],
      );
      expect(solid.a, 1);
      expect(
        () => composeThemeCardSurface(
          card: const Color(0xff777777),
          backing: Colors.white,
          opacityPermille: 900,
          foregrounds: [Colors.white],
        ),
        throwsFormatException,
      );
    },
  );
}

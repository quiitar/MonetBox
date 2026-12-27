import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../support/android_tonal_palette_fixture.dart';

List<Color> _surfaces(ColorScheme s) => [
  s.surface,
  s.surfaceContainerLowest,
  s.surfaceContainerLow,
  s.surfaceContainer,
  s.surfaceContainerHigh,
  s.surfaceContainerHighest,
  s.surfaceDim,
  s.surfaceBright,
];

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first >= second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void _expectReadable(ColorScheme s, String label) {
  for (final (name, background, foreground) in [
    ('primary', s.primary, s.onPrimary),
    ('primaryContainer', s.primaryContainer, s.onPrimaryContainer),
    ('secondary', s.secondary, s.onSecondary),
    ('secondaryContainer', s.secondaryContainer, s.onSecondaryContainer),
    ('tertiary', s.tertiary, s.onTertiary),
    ('tertiaryContainer', s.tertiaryContainer, s.onTertiaryContainer),
    ('error', s.error, s.onError),
    ('errorContainer', s.errorContainer, s.onErrorContainer),
    ('inverse', s.inverseSurface, s.onInverseSurface),
    ('inversePrimary', s.inverseSurface, s.inversePrimary),
  ]) {
    expect(
      _contrast(background, foreground),
      greaterThanOrEqualTo(4.5),
      reason: '$label/$name must be readable',
    );
  }
  for (final surface in _surfaces(s)) {
    for (final text in [s.onSurface, s.onSurfaceVariant]) {
      expect(
        _contrast(surface, text),
        greaterThanOrEqualTo(4.5),
        reason: '$label surface $surface and text $text',
      );
    }
    for (final control in [s.primary, s.outline]) {
      expect(
        _contrast(surface, control),
        greaterThanOrEqualTo(3),
        reason: '$label surface $surface and control $control',
      );
    }
  }
}

void main() {
  test('preset wires are stable, with original Copper as unknown fallback', () {
    expect(AccentPreset.values.map((preset) => preset.name), [
      'copper',
      'ocean',
      'forest',
      'iris',
      'rose',
      'slate',
    ]);
    for (final preset in AccentPreset.values) {
      expect(AccentPreset.fromWire(preset.name), preset);
      expect(
        appThemeSeed(
          dynamicColor: false,
          preset: preset,
          systemAccent: const Color(0xff3d6c9d),
        ),
        preset.seed,
      );
      expect(appThemeSeed(dynamicColor: true, preset: preset), preset.seed);
      expect(
        appThemeSeed(
          dynamicColor: true,
          preset: preset,
          systemAccent: const Color(0x7f3d6c9d),
        ),
        preset.seed,
      );
      expect(
        appThemeSeed(
          dynamicColor: true,
          preset: preset,
          systemAccent: const Color(0xff3d6c9d),
        ),
        const Color(0xff3d6c9d),
      );
    }
    expect(AccentPreset.fromWire(null), AccentPreset.copper);
    expect(AccentPreset.fromWire('future-preset'), AccentPreset.copper);
    expect(AccentPreset.copper.seed, kAppSeedColor);
    expect(AccentPreset.copper.seed, const Color(0xffc6531b));
  });

  test('manual accent never tints the neutral surface ladder', () {
    for (final (brightness, amoled) in [
      (Brightness.light, false),
      (Brightness.dark, false),
      (Brightness.dark, true),
    ]) {
      final baseline = expressiveTheme(brightness: brightness, amoled: amoled);
      for (final seed in AccentPreset.values.map((preset) => preset.seed)) {
        final scheme = expressiveTheme(
          brightness: brightness,
          seed: seed,
          amoled: amoled,
        ).colorScheme;
        expect(_surfaces(scheme), _surfaces(baseline.colorScheme));
        expect(scheme.onSurface, baseline.colorScheme.onSurface);
        expect(scheme.onSurfaceVariant, baseline.colorScheme.onSurfaceVariant);
        _expectReadable(scheme, '$seed/$brightness/$amoled');
        if (amoled) {
          expect(scheme.surface, Colors.black);
          expect(scheme.surfaceContainerLowest, Colors.black);
        }
        final luminances = [
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ].map((color) => color.computeLuminance()).toList();
        for (var i = 1; i < luminances.length; i++) {
          expect(
            brightness == Brightness.dark
                ? luminances[i] > luminances[i - 1]
                : luminances[i] < luminances[i - 1],
            isTrue,
            reason: 'ordered tonal separation must remain visible',
          );
        }
      }
      final accents = AccentPreset.values
          .map(
            (preset) => expressiveTheme(
              brightness: brightness,
              seed: preset.seed,
              amoled: amoled,
            ).colorScheme.primary,
          )
          .toSet();
      expect(accents.length, AccentPreset.values.length);
    }
  });

  test(
    'complete Monet palettes preserve exact Android tones in every mode',
    () {
      for (final seed in [const Color(0xffa9542e), const Color(0xff275e96)]) {
        final palettes = androidTonalPaletteFixture(seed);
        Color tone(String name, int t) => Color(palettes[name]!['$t']!);
        for (final (brightness, amoled) in [
          (Brightness.light, false),
          (Brightness.dark, false),
          (Brightness.dark, true),
        ]) {
          final dark = brightness == Brightness.dark;
          final scheme = expressiveTheme(
            brightness: brightness,
            seed: seed,
            palettes: palettes,
            amoled: amoled,
          ).colorScheme;
          for (final (name, primary, onPrimary, container, onContainer) in [
            (
              'accent1',
              scheme.primary,
              scheme.onPrimary,
              scheme.primaryContainer,
              scheme.onPrimaryContainer,
            ),
            (
              'accent2',
              scheme.secondary,
              scheme.onSecondary,
              scheme.secondaryContainer,
              scheme.onSecondaryContainer,
            ),
            (
              'accent3',
              scheme.tertiary,
              scheme.onTertiary,
              scheme.tertiaryContainer,
              scheme.onTertiaryContainer,
            ),
          ]) {
            expect(primary, tone(name, dark ? 80 : 40));
            expect(onPrimary, tone(name, dark ? 20 : 100));
            expect(container, tone(name, dark ? 30 : 90));
            expect(onContainer, tone(name, dark ? 90 : 10));
          }
          expect(scheme.onSurface, tone('neutral1', dark ? 90 : 10));
          expect(scheme.onSurfaceVariant, tone('neutral2', dark ? 80 : 30));
          if (amoled) {
            expect(scheme.surface, Colors.black);
            expect(scheme.surfaceContainerLowest, Colors.black);
            expect(scheme.surfaceContainerLow, tone('neutral1', 10));
          }
          _expectReadable(scheme, 'Monet/$seed/$brightness/$amoled');
        }
      }
    },
  );

  test(
    'incomplete or nonopaque wallpaper data never create a hybrid scheme',
    () {
      const seed = Color(0xff139697);
      final partial = androidTonalPaletteFixture(const Color(0xffcd431d));
      partial['accent2']!.remove('90');
      final badAlpha = androidTonalPaletteFixture(const Color(0xffcd431d));
      badAlpha['neutral1']!['90'] = 0x7fefefef;
      final wrongContrast = androidTonalPaletteFixture(const Color(0xffcd431d));
      wrongContrast['accent1']!['100'] = wrongContrast['accent1']!['40']!;
      for (final (brightness, amoled) in [
        (Brightness.light, false),
        (Brightness.dark, false),
        (Brightness.dark, true),
      ]) {
        final fallback = expressiveTheme(
          brightness: brightness,
          seed: seed,
          amoled: amoled,
        ).colorScheme;
        for (final invalid in [partial, badAlpha, wrongContrast]) {
          final candidate = expressiveTheme(
            brightness: brightness,
            seed: seed,
            palettes: invalid,
            amoled: amoled,
          ).colorScheme;
          expect(candidate, fallback);
        }
      }
    },
  );
}

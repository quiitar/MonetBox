import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/expressive/expressive_icon_plate.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/ui/theme/theme_composition_safety.dart';
import 'package:lxbox/widgets/blocks.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'custom Material icon roles and row tints are readable $brightness',
      (tester) async {
        final theme = expressiveTheme(brightness: brightness);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Column(
                children: [
                  for (final tone in ExpressiveIconTone.values)
                    ExpressiveIconPlate(
                      icon: Icons.settings,
                      tone: tone,
                      shape: ExpressiveIconShape.petals,
                    ),
                  Block(
                    rowTint: (_, _) => theme.colorScheme.primary,
                    children: const [Text('One'), Text('Two')],
                  ),
                ],
              ),
            ),
          ),
        );
        final plates = find.byType(ExpressiveIconPlate);
        expect(plates, findsNWidgets(ExpressiveIconTone.values.length));
        for (final element in plates.evaluate()) {
          final plate = element.widget as ExpressiveIconPlate;
          final pair = plate.colors(theme.colorScheme);
          expect(
            ThemeCompositionSafety.contrastRatio(
              pair.background,
              pair.foreground,
            ),
            greaterThanOrEqualTo(3),
          );
        }
        final first = find
            .ancestor(of: find.text('One'), matching: find.byType(Material))
            .first;
        final surface = tester.widget<Material>(first).color!;
        expect(surface, isNot(theme.colorScheme.surfaceContainerLow));
        expect(
          ThemeCompositionSafety.contrastRatio(
            surface,
            theme.colorScheme.onSurface,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ThemeCompositionSafety.contrastRatio(
            surface,
            theme.colorScheme.onSurfaceVariant,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ThemeCompositionSafety.opaqueSurfaceReadable(
            surface,
            theme.colorScheme,
          ),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}

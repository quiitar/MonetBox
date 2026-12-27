import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/accent_palette_picker.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _option(String name) => find.byKey(ValueKey('accent-palette-$name'));

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

void main() {
  for (final (width, scale, available) in [
    (320.0, 1.7, false),
    (400.0, 1.0, true),
    (720.0, 1.0, true),
  ]) {
    testWidgets('named exclusive palette choices fit $width / $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final selected = ValueNotifier((true, AccentPreset.copper));
      addTearDown(selected.dispose);
      final changes = <(bool, AccentPreset)>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          builder: (context, navigator) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: scale > 1,
            ),
            child: navigator!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ValueListenableBuilder<(bool, AccentPreset)>(
                valueListenable: selected,
                builder: (context, choice, _) => AccentPalettePicker(
                  selectedPreset: choice.$2,
                  dynamicColor: choice.$1,
                  dynamicColorAvailable: available,
                  onChanged: (useWallpaper, preset) {
                    changes.add((useWallpaper, preset));
                    selected.value = (useWallpaper, preset);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await _idle(tester);
      expect(changes, isEmpty);
      expect(_option('system'), available ? findsOneWidget : findsNothing);

      Future<void> tap(String name) async {
        final tile = _option(name);
        await tester.ensureVisible(tile);
        await _idle(tester);
        expect(tile.hitTestable(), findsOneWidget);
        final size = tester.getSize(tile);
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(48));
        await tester.tap(tile);
        await _idle(tester);
      }

      // Unsupported wallpaper uses the fallback. Re-choosing this exact
      // fallback is still an explicit switch away from the latent preference.
      if (!available) {
        await tap('copper');
        expect(changes.single, (false, AccentPreset.copper));
      }
      for (final preset in AccentPreset.values) {
        await tap(preset.name);
        expect(selected.value, (false, preset));
        expect(_option(preset.name), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.text('Slate')),
        isSemantics(
          label: 'Slate',
          isInMutuallyExclusiveGroup: true,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      final count = changes.length;
      await tap(AccentPreset.slate.name);
      expect(changes, hasLength(count)); // selected manual tile is idempotent
      if (available) {
        await tap('system');
        expect(selected.value, (true, AccentPreset.slate));
        await tap('system');
        expect(changes.last, (true, AccentPreset.slate));
        expect(changes, hasLength(count + 1));
        await tap('ocean');
        expect(selected.value, (false, AccentPreset.ocean));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

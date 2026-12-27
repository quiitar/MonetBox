import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderPhysicalShape;
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/screens/onboarding/onboarding_screen.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/widgets/expressive/accent_palette_picker.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

Color _background(WidgetTester tester, Finder label) {
  // ListTile paints its tileColor on the ancestor Material as an Ink
  // decoration. Otherwise the nearest actual PhysicalShape owns the color.
  final ink = find.ancestor(of: label, matching: find.byType(Ink));
  if (ink.evaluate().isNotEmpty) {
    final decoration = tester.widget<Ink>(ink.first).decoration;
    final color = switch (decoration) {
      ShapeDecoration() => decoration.color,
      BoxDecoration() => decoration.color,
      _ => null,
    };
    if (color != null && color.a == 1) return color;
  }
  final surface = find.ancestor(
    of: label,
    matching: find.byType(PhysicalShape),
  );
  return tester.renderObject<RenderPhysicalShape>(surface.first).color;
}

Future<void> _readableFrames(
  WidgetTester tester,
  Finder label, {
  double minimum = 4.5,
}) async {
  expect(label, findsOneWidget);
  for (var frame = 0; frame <= 5; frame++) {
    final paragraph = tester.renderObject<RenderParagraph>(label);
    final ink = paragraph.text.style!.color!;
    final background = _background(tester, label);
    expect(
      ExpressiveMotion.contrastRatio(background, ink),
      greaterThanOrEqualTo(minimum),
      reason: 'painted pair at frame $frame: $background / $ink',
    );
    await tester.pump(const Duration(milliseconds: 42));
  }
  expect(tester.takeException(), isNull);
}

Widget _app(ThemeData theme, Widget body) => MaterialApp(
  theme: theme,
  themeAnimationDuration: Duration.zero,
  home: Scaffold(body: body),
);

void main() {
  final light = expressiveTheme(brightness: Brightness.light);
  final dark = expressiveTheme(brightness: Brightness.dark);
  const label = 'Inheriting label';

  testWidgets(
    'generic pressable keeps inherited ink readable on atomic theme change',
    (tester) async {
      Widget page(ThemeData theme) => _app(
        theme,
        Builder(
          builder: (context) => ExpressivePressable(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            onTap: () {},
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Text(label),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(light));
      await tester.pumpAndSettle();
      final text = find.text(label);
      final element = tester.element(text);
      await tester.pumpWidget(page(dark));
      expect(tester.element(text), same(element));
      await _readableFrames(tester, text);
      await tester.pumpWidget(page(light));
      await _readableFrames(tester, text);
    },
  );

  testWidgets(
    'explicit icon ink and shaped Material background already change together',
    (tester) async {
      const key = ValueKey('contrast-icon');
      Widget page(ThemeData theme) => _app(
        theme,
        ExpressiveIconButton(
          key: key,
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () {},
        ),
      );
      await tester.pumpWidget(page(light));
      await tester.pumpAndSettle();
      final glyph = find.descendant(
        of: find.byKey(key),
        matching: find.byType(RichText),
      );
      await tester.pumpWidget(page(dark));
      await _readableFrames(tester, glyph, minimum: 3);
      await tester.pumpWidget(page(light));
      await _readableFrames(tester, glyph, minimum: 3);
    },
  );

  Widget welcome() => MaterialApp(
    theme: light,
    themeAnimationDuration: Duration.zero,
    home: MonetBoxOnboardingScreen(
      initialDraft: const OnboardingAppearanceDraft(
        appearance: ExpressiveAppearance.system,
        dynamicColor: false,
      ),
      onImport: (_, _, _) async => null,
      onComplete: (_) async {},
    ),
  );
  void welcomePhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  testWidgets('first-run import method keeps actual inherited ink readable', (
    tester,
  ) async {
    welcomePhone(tester);
    await tester.pumpWidget(welcome());
    await tester.pumpAndSettle();
    final quick = find.byKey(const ValueKey('onboarding-quick-subscription'));
    await tester.ensureVisible(quick);
    await tester.tap(quick);
    await tester.pumpAndSettle();
    final method = find.byKey(const ValueKey('onboarding-manual-link'));
    final text = find.descendant(of: method, matching: find.byType(Text)).first;
    final element = tester.element(text);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    expect(tester.element(text), same(element));
    await _readableFrames(tester, text);
  });

  testWidgets('first-run radio title is readable as the actual draft changes', (
    tester,
  ) async {
    welcomePhone(tester);
    await tester.pumpWidget(welcome());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    final radio = find.byKey(const ValueKey('onboarding-appearance-dark'));
    await tester.ensureVisible(radio);
    await tester.pumpAndSettle();
    final label = find.text('Dark');
    final element = tester.element(label);
    await tester.tap(radio);
    await tester.pump();
    expect(tester.element(label), same(element));
    await _readableFrames(tester, label);
  });

  for (final label in [
    'System',
    'Light',
    'Allow rotation',
    'Rotate to landscape when the device turns — handy on tablets. Follows the system auto-rotate setting.',
    'Two columns on wide screens',
    'Show the node list in two columns when the window is at least 600 dp wide (tablets, landscape, split-screen).',
    'System default',
    'English',
    'Русский',
    '中文（简体）',
  ]) {
    testWidgets('settings native tile preserves readable ink: $label', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(ThemeData theme) => _app(
        theme,
        AppearanceTab(
          loaded: true,
          allowRotation: false,
          nodeListTwoColumns: false,
          padding: const EdgeInsets.all(12),
          onAllowRotationChanged: (_) {},
          onNodeListTwoColumnsChanged: (_) {},
        ),
      );
      await tester.pumpWidget(page(light));
      await tester.pumpAndSettle();
      final text = find.text(label);
      if (text.evaluate().isEmpty) {
        await tester.scrollUntilVisible(text, 250);
      } else {
        await tester.ensureVisible(text);
      }
      await tester.pumpAndSettle();
      final element = tester.element(text);
      await tester.pumpWidget(page(dark));
      expect(tester.element(text), same(element));
      await _readableFrames(tester, text);
    });
  }

  testWidgets('accent palette controls already use explicit role-paired ink', (
    tester,
  ) async {
    Widget page(ThemeData theme) => _app(
      theme,
      AccentPalettePicker(
        selectedPreset: AccentPreset.copper,
        dynamicColor: false,
        dynamicColorAvailable: true,
        onChanged: (_, _) {},
      ),
    );
    await tester.pumpWidget(page(light));
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('accent-palette-copper'));
    final text = find.descendant(of: tile, matching: find.byType(Text)).first;
    await tester.pumpWidget(page(dark));
    await _readableFrames(tester, text);
  });
}

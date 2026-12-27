import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show themeNotifier;
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/screens/onboarding/onboarding_screen.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _control(String key) => find.byKey(ValueKey('onboarding-$key'));
Finder _palette(String key) => find.byKey(ValueKey('accent-palette-$key'));

void main() {
  for (final skip in [false, true]) {
    testWidgets('onboarding palette preview is local; skip=$skip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = OnboardingAppearanceDraft.fromNotifier(themeNotifier);
      final choices = <OnboardingAppearanceDraft?>[];
      var writes = 0;
      SettingsStorage.saveObserver = (_) => writes++;
      addTearDown(() => SettingsStorage.saveObserver = null);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, navigator) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.7),
              disableAnimations: true,
            ),
            child: navigator!,
          ),
          home: MonetBoxOnboardingScreen(
            initialDraft: const OnboardingAppearanceDraft(
              appearance: ExpressiveAppearance.light,
              dynamicColor: false,
              accentPreset: AccentPreset.copper,
            ),
            onImport: (_, _, _) async => null,
            onComplete: (draft) async => choices.add(draft),
          ),
        ),
      );
      Future<void> idle() async {
        await tester.pumpAndSettle(
          const Duration(milliseconds: 16),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 3),
        );
        expect(tester.takeException(), isNull);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await idle();
        expect(target.hitTestable(), findsOneWidget);
        await tester.tap(target);
        await idle();
      }

      await idle();
      await tap(_control('next'));
      final before = Theme.of(tester.element(_control('next'))).colorScheme;
      await tap(_palette('ocean'));
      final after = Theme.of(tester.element(_control('next'))).colorScheme;
      expect(after.primary, isNot(before.primary));
      expect(
        after.primary,
        themeNotifier
            .previewTheme(
              appearance: ExpressiveAppearance.light,
              dynamicColor: false,
              accentPreset: AccentPreset.ocean,
              platformBrightness: Brightness.light,
            )
            .colorScheme
            .primary,
      );
      expect(choices, isEmpty);
      // Going back and forward preserves the preview, not just its seed.
      await tap(_control('back'));
      expect(
        Theme.of(tester.element(_control('next'))).colorScheme.primary,
        after.primary,
      );
      await tap(_control('next'));
      await tap(_control('next'));
      expect(
        Theme.of(tester.element(_control('finish'))).colorScheme.primary,
        after.primary,
      );
      expect(themeNotifier.accentPreset, saved.accentPreset);
      expect(themeNotifier.dynamicColor, saved.dynamicColor);
      expect(writes, 0);
      await tap(_control(skip ? 'skip' : 'finish'));
      expect(choices, hasLength(1));
      if (skip) {
        expect(choices.single, isNull);
      } else {
        expect(choices.single!.accentPreset, AccentPreset.ocean);
        expect(choices.single!.dynamicColor, isFalse);
      }
      expect(writes, 0); // storage belongs to root's completion callback
    });
  }
}

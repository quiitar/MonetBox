import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier;
import 'package:lxbox/screens/onboarding/onboarding_appearance.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  testWidgets('a small phone can choose appearance without saving the draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final notifier = ThemeNotifier();
    addTearDown(notifier.dispose);
    final initial = OnboardingAppearanceDraft.fromNotifier(notifier);
    var draft = initial;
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
        home: StatefulBuilder(
          builder: (context, setState) => Theme(
            data: notifier.previewTheme(
              appearance: draft.appearance,
              dynamicColor: draft.dynamicColor,
              platformBrightness: Brightness.light,
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: OnboardingAppearanceStep(
                  draft: draft,
                  notifier: notifier,
                  onChanged: (next) => setState(() => draft = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('onboarding-appearance-preview')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('onboarding-system-colors')),
      findsNothing,
    );
    for (final (label, mode) in [
      ('dark', ExpressiveAppearance.dark),
      ('amoled', ExpressiveAppearance.amoled),
      ('light', ExpressiveAppearance.light),
    ]) {
      final tile = find.byKey(ValueKey('onboarding-appearance-$label'));
      await tester.scrollUntilVisible(tile, 120);
      await tester.pumpAndSettle();
      if (tile.hitTestable().evaluate().isEmpty) {
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
      }
      expect(tile.hitTestable(), findsOneWidget);
      expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(draft.appearance, mode);
      expect(notifier.appearanceMode, initial.appearance);
      expect(writes, 0);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    expect(writes, 0);
    expect(notifier.dynamicColor, initial.dynamicColor);
  });
}

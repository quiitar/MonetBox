import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/accent_palette_picker.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

void main() {
  testWidgets('palette feedback names accepted choices exactly once', (
    tester,
  ) async {
    final harness = Harness();
    harness.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
    final state = ValueNotifier((false, AccentPreset.copper));
    var changes = 0;
    await tester.pumpWidget(
      ThemeFeedbackScope(
        dispatcher: harness.dispatcher,
        refresh: (_) {},
        child: MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder<(bool, AccentPreset)>(
                valueListenable: state,
                builder: (_, choice, _) => AccentPalettePicker(
                  selectedPreset: choice.$2,
                  dynamicColor: choice.$1,
                  dynamicColorAvailable: true,
                  onChanged: (dynamic, preset) {
                    changes++;
                    state.value = (dynamic, preset);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(harness.driver.calls, isEmpty);
    Future<void> tap(String option) async {
      harness.clock.advance(200);
      final finder = find.byKey(ValueKey('accent-palette-$option'));
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap('copper');
    expect(changes, 0);
    expect(harness.driver.calls, isEmpty);
    await tap('ocean');
    expect(changes, 1);
    expect(
      harness.driver.calls.single.action,
      ThemeFeedbackAction.settingsAccent,
    );
    await tap('system');
    expect(changes, 2);
    expect(
      harness.driver.calls.last.action,
      ThemeFeedbackAction.settingsDynamicColor,
    );
    await tap('system');
    expect(changes, 2);
    expect(harness.driver.calls, hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
    state.dispose();
  });
  testWidgets(
    'explicit top bar back action is scoped, a programmatic pop is not',
    (tester) async {
      final harness = Harness();
      harness.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: harness.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            navigatorKey: navKey,
            theme: expressiveTheme(brightness: Brightness.light),
            home: const Scaffold(body: Text('Root')),
          ),
        ),
      );
      void push() => navKey.currentState!.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              const Scaffold(appBar: ExpressiveTopBar(title: Text('Nested'))),
        ),
      );
      push();
      await tester.pumpAndSettle();
      expect(harness.driver.calls, isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Root'), findsOneWidget);
      expect(
        harness.driver.calls.single.action,
        ThemeFeedbackAction.commonBack,
      );
      push();
      await tester.pumpAndSettle();
      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(harness.driver.calls, hasLength(1));
    },
  );
}

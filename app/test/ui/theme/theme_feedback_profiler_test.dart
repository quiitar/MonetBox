import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/stats_screen/profiler_filter.dart';
import 'package:lxbox/screens/stats_screen/profiler_filter_sheet.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/widgets/app_bottom_sheet.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

void main() {
  testWidgets(
    'actual modal tab and checkbox emit only on a changed user selection',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final filter = ProfilerFilter();
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            navigatorKey: navKey,
            home: const Scaffold(body: Text('Root')),
          ),
        ),
      );
      // Programmatic opening itself is not a user action.
      showProfilerFilterSheet(
        navKey.currentContext!,
        filter: filter,
        showAppTab: true,
        seenApps: const {},
        hasUnattributed: true,
      );
      await tester.pumpAndSettle();
      expect(h.driver.calls, isEmpty);
      await tester.tap(find.text('Protocol'));
      await tester.pumpAndSettle();
      expect(h.driver.calls, isEmpty);
      await tester.tap(find.text('App'));
      await tester.pumpAndSettle();
      expect(
        h.driver.calls.single.action,
        ThemeFeedbackAction.overlaysSheetTab,
      );
      h.clock.advance(200);
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();
      expect(filter.includeUnattributed, isTrue);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.commonCheckbox);
      expect(h.driver.calls, hasLength(2));
      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(h.driver.calls, hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
      filter.dispose();
    },
  );
  testWidgets(
    'generic shared modal controls inherit overlay role without route playback',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final navKey = GlobalKey<NavigatorState>();
      var actions = 0;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            navigatorKey: navKey,
            home: const Scaffold(body: Text('Root')),
          ),
        ),
      );
      showAppBottomSheet<void>(
        context: navKey.currentContext!,
        builder: (_) => ExpressivePressable(
          onTap: () => actions++,
          child: const SizedBox(
            height: 64,
            child: Center(child: Text('Modal action')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(h.driver.calls, isEmpty);
      await tester.tap(find.text('Modal action'));
      await tester.pumpAndSettle();
      expect(actions, 1);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.overlaysGeneric);
      navKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(h.driver.calls, hasLength(1));
    },
  );
}

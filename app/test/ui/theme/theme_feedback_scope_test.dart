import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;

void main() {
  testWidgets(
    'a scoped owner refreshes consent at accepted input and never from build',
    (tester) async {
      final h = Harness();
      final proposal = feedback(ThemeFeedbackCue(sound: tick, haptic: pulse));
      h.configure(proposal);
      var refreshes = 0;
      var actions = 0;
      late ThemeFeedbackBinding binding;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) => refreshes++,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  style: const ButtonStyle(enableFeedback: false),
                  onPressed: () {
                    binding = ThemeFeedbackScope.recordAccepted(
                      context,
                      ThemeFeedbackAction.sourceAdd,
                      stock: ThemeFeedbackStockCues.materialTap,
                    );
                    actions++;
                  },
                  child: const Text('Add'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(refreshes, 0);
      expect(h.driver.calls, isEmpty);
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(refreshes, 1);
      expect(actions, 1);
      expect(binding.owned, isTrue);
      expect(binding.receipt, isNotNull);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.sourceAdd);
    },
  );

  testWidgets(
    'a silent visual specimen and a failed refresh suppress output, not callback',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      var actions = 0;
      final results = <ThemeFeedbackBinding>[];
      Widget surface() => MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              style: const ButtonStyle(enableFeedback: false),
              onPressed: () {
                results.add(
                  ThemeFeedbackScope.recordAccepted(
                    context,
                    ThemeFeedbackAction.commonTap,
                    stock: ThemeFeedbackStockCues.materialTap,
                    legacyMaterialTap: true,
                  ),
                );
                actions++;
              },
              child: const Text('Try'),
            ),
          ),
        ),
      );
      await tester.pumpWidget(ThemeFeedbackScope.silent(child: surface()));
      await tester.tap(find.text('Try'));
      await tester.pump();
      expect(actions, 1);
      expect(results.single.owned, isTrue);
      expect(results.single.receipt, isNull);
      expect(h.driver.calls, isEmpty);
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) => throw StateError('unavailable policy'),
          child: surface(),
        ),
      );
      await tester.tap(find.text('Try'));
      await tester.pump();
      expect(actions, 2);
      expect(results.last.owned, isTrue);
      expect(h.driver.calls, isEmpty);
    },
  );

  testWidgets('a hidden route cannot fall through to legacy feedback', (
    tester,
  ) async {
    final h = Harness();
    h.configure(null, approved: false, hasRoute: false);
    late ThemeFeedbackBinding result;
    await tester.pumpWidget(
      ThemeFeedbackScope(
        dispatcher: h.dispatcher,
        refresh: (_) {},
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                style: const ButtonStyle(enableFeedback: false),
                onPressed: () => result = ThemeFeedbackScope.recordAccepted(
                  context,
                  ThemeFeedbackAction.commonTap,
                  stock: ThemeFeedbackStockCues.materialTap,
                  legacyMaterialTap: true,
                ),
                child: const Text('Late input'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Late input'));
    await tester.pump();
    expect(result.owned, isTrue);
    expect(result.receipt, isNull);
    expect(h.driver.calls, isEmpty);
  });

  testWidgets(
    'a retained-route surface change invalidates old feedback without a new cue',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final generation = h.dispatcher.generation;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  style: const ButtonStyle(enableFeedback: false),
                  onPressed: () =>
                      ThemeFeedbackScope.routeSurfaceChanged(context),
                  child: const Text('Change surface'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Change surface'));
      await tester.pump();
      expect(h.dispatcher.generation, greaterThan(generation));
      expect(h.driver.calls, isEmpty);
    },
  );
}

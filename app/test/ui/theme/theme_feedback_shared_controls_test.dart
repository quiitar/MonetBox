import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:lxbox/widgets/expressive/theme_feedback_popup_menu_item.dart';

import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse, environment;

void main() {
  testWidgets(
    'a real pressable accepts touch, keyboard and accessibility once each',
    (tester) async {
      final platform = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platform.add(call.method);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var actions = 0;
      const targetKey = ValueKey('accepted-input');
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: ExpressivePressable(
                  key: targetKey,
                  focusNode: focus,
                  feedbackAction: ThemeFeedbackAction.sourceAdd,
                  onTap: () => actions++,
                  child: const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Add'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final target = find.byKey(targetKey);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(actions, 1);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.sourceAdd);
      h.clock.advance(110);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(actions, 2);
      expect(h.driver.calls.length, 2);
      h.clock.advance(110);
      tester.semantics.tap(find.semantics.byLabel('Add'));
      await tester.pumpAndSettle();
      expect(actions, 3);
      expect(h.driver.calls.length, 3);
      expect(
        platform.where(
          (m) => m == 'SystemSound.play' || m == 'HapticFeedback.vibrate',
        ),
        isEmpty,
      );

      h.clock.advance(110);
      final gesture = await tester.startGesture(tester.getCenter(target));
      await gesture.moveBy(const Offset(250, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(actions, 3);
      expect(h.driver.calls.length, 3);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'unapproved scoped pressable restores one framework click, specimen restores none',
    (tester) async {
      final platform = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platform.add(call.method);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final h = Harness();
      h.configure(
        feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)),
        approved: false,
      );
      var actions = 0;
      Widget surface() => MaterialApp(
        home: Scaffold(
          body: Center(
            child: ExpressivePressable(
              onTap: () => actions++,
              child: const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Choose'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: surface(),
        ),
      );
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(actions, 1);
      expect(platform.where((m) => m == 'SystemSound.play'), hasLength(1));
      expect(h.driver.calls, isEmpty);
      await tester.pumpWidget(ThemeFeedbackScope.silent(child: surface()));
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(actions, 2);
      expect(platform.where((m) => m == 'SystemSound.play'), hasLength(1));
      expect(h.driver.calls, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'one actual setting switch change emits once from row or native switch',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      var enabled = false;
      var changes = 0;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: BlockSwitchRow(
                  title: 'Option',
                  value: enabled,
                  onChanged: (next) => setState(() {
                    enabled = next;
                    changes++;
                  }),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Option'));
      await tester.pumpAndSettle();
      expect(enabled, isTrue);
      expect(changes, 1);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.commonSwitch);
      h.clock.advance(110);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(enabled, isFalse);
      expect(changes, 2);
      expect(h.driver.calls.length, 2);
      expect(h.driver.calls.last.action, ThemeFeedbackAction.commonSwitch);
    },
  );

  testWidgets(
    'a known primary surface supplies a real typed generic fallback',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick)));
      var count = 0;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: ThemeFeedbackRoleScope(
                group: ThemeFeedbackGroup.servers,
                child: ExpressivePressable(
                  onTap: () => count++,
                  child: const Text('Other server action'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Other server action'));
      await tester.pumpAndSettle();
      expect(count, 1);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.serversGeneric);
    },
  );

  for (final (soundEnabled, hapticEnabled) in [(true, false), (false, true)]) {
    testWidgets(
      'stock-only mixed master preserves the allowed platform axis $soundEnabled/$hapticEnabled',
      (tester) async {
        final h = Harness();
        h.configure(
          null,
          approved: false,
          policy: environment(
            soundMasterEnabled: soundEnabled,
            hapticMasterEnabled: hapticEnabled,
          ),
        );
        final platform = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          platform.add(call.method);
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        final old = HapticService.I.enabled;
        HapticService.I.enabled = true;
        addTearDown(() => HapticService.I.enabled = old);
        var toggles = 0;
        await tester.pumpWidget(
          ThemeFeedbackScope(
            dispatcher: h.dispatcher,
            refresh: (_) {},
            child: MaterialApp(
              home: Scaffold(
                body: BlockSwitchRow(
                  title: 'Mixed master',
                  value: false,
                  onChanged: (_) => toggles++,
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mixed master'));
        await tester.pumpAndSettle();
        expect(toggles, 1);
        expect(
          h.driver.calls,
          isEmpty,
          reason: 'stock must not wait on custom driver readiness',
        );
        expect(
          platform.where((m) => m == 'SystemSound.play'),
          hasLength(soundEnabled ? 1 : 0),
        );
        expect(
          platform.where((m) => m == 'HapticFeedback.vibrate'),
          hasLength(hapticEnabled ? 1 : 0),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'a real popup item keeps native semantics and emits one selected action, never on open or disabled entry',
    (tester) async {
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      final choices = <String>[];
      final platform = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platform.add(call.method);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => FilledButton(
                  style: const ButtonStyle(enableFeedback: false),
                  onPressed: () async {
                    final chosen = await showMenu<String>(
                      context: context,
                      position: const RelativeRect.fromLTRB(20, 20, 0, 0),
                      items: const [
                        ThemeFeedbackPopupMenuItem(
                          value: 'ping',
                          feedbackAction: ThemeFeedbackAction.nodePing,
                          child: Text('Ping node'),
                        ),
                        ThemeFeedbackPopupMenuItem(
                          value: 'disabled',
                          feedbackAction: ThemeFeedbackAction.nodeSelect,
                          enabled: false,
                          child: Text('Not available'),
                        ),
                      ],
                    );
                    if (chosen != null) choices.add(chosen);
                  },
                  child: const Text('Open menu'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open menu'));
      await tester.pumpAndSettle();
      expect(h.driver.calls, isEmpty);
      await tester.tap(find.text('Not available'));
      await tester.pumpAndSettle();
      expect(h.driver.calls, isEmpty);
      expect(choices, isEmpty);
      tester.semantics.tap(find.semantics.byLabel('Ping node'));
      await tester.pumpAndSettle();
      expect(choices, ['ping']);
      expect(h.driver.calls.single.action, ThemeFeedbackAction.nodePing);
      expect(platform.where((m) => m == 'SystemSound.play'), isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

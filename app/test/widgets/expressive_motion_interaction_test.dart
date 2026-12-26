import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  Widget wrap(Widget child, {bool reduced = false}) => MaterialApp(
    theme: expressiveTheme(brightness: Brightness.light),
    builder: (context, navigator) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: navigator!,
    ),
    home: child,
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 20),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  }

  test(
    'touch, local motion, effects and full routes have distinct budgets',
    () {
      expect(ExpressiveMotion.pressDown.inMilliseconds, 95);
      expect(ExpressiveMotion.pressSettle.inMilliseconds, 190);
      expect(ExpressiveMotion.quickSpatial.inMilliseconds, 250);
      expect(ExpressiveMotion.effects.inMilliseconds, 170);
      expect(ExpressiveMotion.spatial.inMilliseconds, 320);
      expect(ExpressiveMotion.reverse.inMilliseconds, 260);
    },
  );

  testWidgets(
    'a spring retarget keeps position and velocity; it settles exactly',
    (tester) async {
      final controller = AnimationController.unbounded(vsync: tester, value: 0);
      addTearDown(controller.dispose);
      ExpressiveMotion.move(
        controller,
        2,
        reduceMotion: false,
        profile: ExpressiveMotion.quickSpring,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      final value = controller.value;
      final velocity = controller.velocity;
      expect(value, inExclusiveRange(0, 2));
      expect(velocity, greaterThan(0));
      ExpressiveMotion.move(
        controller,
        0,
        reduceMotion: false,
        profile: ExpressiveMotion.quickSpring,
      );
      expect(controller.value, closeTo(value, .001));
      expect(controller.velocity, closeTo(velocity, .001));
      await settle(tester);
      expect(controller.value, 0);
      expect(controller.isAnimating, isFalse);
      // An impulse animates from the existing resting position without a jump.
      controller.value = 1;
      ExpressiveMotion.move(
        controller,
        1,
        reduceMotion: false,
        profile: ExpressiveMotion.quickSpring,
        velocityImpulse: 2,
      );
      expect(controller.value, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(controller.value, greaterThan(1));
      await settle(tester);
      expect(controller.value, 1);
    },
  );

  testWidgets(
    'quick repeated touches keep a continuous scale and drag cancels it',
    (tester) async {
      const key = ValueKey('touch');
      var taps = 0;
      double scale() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byKey(key),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .entry(0, 0);
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: Center(
              child: ExpressivePressable(
                key: key,
                onTap: () => taps++,
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
          ),
        ),
      );
      final point = tester.getCenter(find.byKey(key));
      final first = await tester.startGesture(point);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(scale(), lessThan(1));
      await first.up();
      await tester.pump(const Duration(milliseconds: 15));
      final before = scale();
      final second = await tester.startGesture(point);
      expect(scale(), closeTo(before, .001));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 95));
      expect(scale(), closeTo(.97, .003));
      await second.moveBy(const Offset(35, 0));
      await settle(tester);
      expect(scale(), 1);
      await second.up();
      await settle(tester);
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'turning off motion during a press cancels its transform immediately',
    (tester) async {
      const key = ValueKey('touch');
      double scale() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byKey(key),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .entry(0, 0);
      Widget app(bool reduced) => wrap(
        Scaffold(
          body: Center(
            child: ExpressivePressable(
              key: key,
              onTap: () {},
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
        reduced: reduced,
      );
      await tester.pumpWidget(app(false));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(key)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      expect(scale(), lessThan(1));
      await tester.pumpWidget(app(true));
      expect(scale(), 1);
      await gesture.cancel();
      await settle(tester);
      expect(scale(), 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending refresh pauses behind a nonopaque dialog, resumes and finishes upright',
    (tester) async {
      const key = ValueKey('refresh');
      var active = true;
      late StateSetter update;
      await tester.pumpWidget(
        wrap(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Scaffold(
                body: Column(
                  children: [
                    ExpressiveRotatingIcon(
                      key: key,
                      active: active,
                      child: const Icon(Icons.refresh),
                    ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('Confirm'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      Animation<double> turns() => tester
          .widget<RotationTransition>(
            find.descendant(
              of: find.byKey(key, skipOffstage: false),
              matching: find.byType(RotationTransition, skipOffstage: false),
            ),
          )
          .turns;
      await tester.pump(const Duration(milliseconds: 300));
      expect(turns().value, inExclusiveRange(0, 1));
      await tester.tap(find.text('Confirm'));
      await settle(tester);
      final parked = turns().value;
      await tester.pump(const Duration(milliseconds: 150));
      expect(turns().value, parked);
      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(turns().value, isNot(closeTo(parked, .001)));
      update(() => active = false);
      await settle(tester);
      expect(turns().value % 1, closeTo(0, .001));
    },
  );

  testWidgets(
    'offstage refresh completes without ticking, then settles on return',
    (tester) async {
      const key = ValueKey('refresh');
      Widget app(bool active, bool visible) => wrap(
        Scaffold(
          body: TickerMode(
            enabled: visible,
            child: Offstage(
              offstage: !visible,
              child: ExpressiveRotatingIcon(
                key: key,
                active: active,
                child: const Icon(Icons.refresh),
              ),
            ),
          ),
        ),
      );
      Animation<double> turns() => tester
          .widget<RotationTransition>(
            find.descendant(
              of: find.byKey(key, skipOffstage: false),
              matching: find.byType(RotationTransition, skipOffstage: false),
            ),
          )
          .turns;
      await tester.pumpWidget(app(true, true));
      await tester.pump(const Duration(milliseconds: 275));
      await tester.pumpWidget(app(true, false));
      final parked = turns().value;
      await settle(tester);
      await tester.pumpWidget(app(false, false));
      await settle(tester);
      expect(turns().value, parked);
      await tester.pumpWidget(app(false, true));
      await settle(tester);
      expect(turns().value % 1, closeTo(0, .001));
    },
  );

  testWidgets('a request can restart mid-settle and reduced motion stops it', (
    tester,
  ) async {
    const key = ValueKey('refresh');
    Widget app(bool busy, bool reduced) => wrap(
      Scaffold(
        body: ExpressiveRotatingIcon(
          key: key,
          active: busy,
          child: const Icon(Icons.refresh),
        ),
      ),
      reduced: reduced,
    );
    Animation<double> turns() => tester
        .widget<RotationTransition>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(RotationTransition),
          ),
        )
        .turns;
    await tester.pumpWidget(app(true, false));
    await tester.pump(const Duration(milliseconds: 275));
    await tester.pumpWidget(app(false, false));
    await tester.pump(const Duration(milliseconds: 45));
    final settling = turns().value;
    expect(settling, inExclusiveRange(0, 1));
    await tester.pumpWidget(app(true, false));
    expect(turns().value, closeTo(settling, .001));
    await tester.pumpWidget(app(true, true));
    expect(turns().value, 0);
    await settle(tester);
    await tester.pumpWidget(app(true, false));
    await tester.pump(const Duration(milliseconds: 150));
    expect(turns().value, greaterThan(0));
    await tester.pumpWidget(app(false, false));
    await settle(tester);
    expect(turns().value % 1, closeTo(0, .001));
  });
}

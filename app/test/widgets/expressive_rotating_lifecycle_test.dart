import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

const _key = ValueKey('lifecycle-refresh');

Widget _app({required bool active, bool reduced = false}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
    child: child!,
  ),
  home: Scaffold(
    body: ExpressiveRotatingIcon(
      key: _key,
      active: active,
      child: const Icon(Icons.refresh),
    ),
  ),
);

double _angle(WidgetTester tester) => tester
    .widget<RotationTransition>(
      find.descendant(
        of: find.byKey(_key),
        matching: find.byType(RotationTransition),
      ),
    )
    .turns
    .value;

void _lifecycle(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.handleAppLifecycleStateChanged(state);

Future<void> _start(WidgetTester tester) async {
  _lifecycle(tester, AppLifecycleState.resumed);
  addTearDown(() => _lifecycle(tester, AppLifecycleState.resumed));
  await tester.pumpWidget(_app(active: true));
  await tester.pump(const Duration(milliseconds: 275));
  expect(_angle(tester), inExclusiveRange(0, 1));
}

void main() {
  testWidgets('pending rotation parks while inactive and resumes its phase', (
    tester,
  ) async {
    await _start(tester);
    final parked = _angle(tester);

    // Android's permission/other system overlays can leave this route
    // current and its TickerMode enabled even though the app is inactive.
    _lifecycle(tester, AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_angle(tester), closeTo(parked, .001));
    expect(tester.binding.hasScheduledFrame, isFalse);

    _lifecycle(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(_angle(tester), closeTo(parked, .001));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_angle(tester), isNot(closeTo(parked, .001)));

    await tester.pumpWidget(_app(active: false));
    await tester.pumpAndSettle();
    expect(_angle(tester) % 1, closeTo(0, .001));
  });

  testWidgets(
    'completion while inactive snaps upright without replay on resume',
    (tester) async {
      await _start(tester);
      _lifecycle(tester, AppLifecycleState.inactive);
      await tester.pumpWidget(_app(active: false));
      expect(_angle(tester) % 1, closeTo(0, .001));
      await tester.pumpAndSettle();
      _lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(_angle(tester) % 1, closeTo(0, .001));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('inactive transition interrupts an in-flight completion settle', (
    tester,
  ) async {
    await _start(tester);
    await tester.pumpWidget(_app(active: false));
    await tester.pump(const Duration(milliseconds: 35));
    expect(_angle(tester), inExclusiveRange(0, 1));

    _lifecycle(tester, AppLifecycleState.inactive);
    await tester.pump();
    expect(_angle(tester) % 1, closeTo(0, .001));
    _lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('restoring motion while inactive cannot restart a pending tick', (
    tester,
  ) async {
    await _start(tester);
    _lifecycle(tester, AppLifecycleState.inactive);
    await tester.pumpWidget(_app(active: true, reduced: true));
    expect(_angle(tester), 0);
    await tester.pumpWidget(_app(active: true));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_angle(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    _lifecycle(tester, AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_angle(tester), greaterThan(0));
    await tester.pumpWidget(_app(active: true, reduced: true));
    expect(_angle(tester), 0);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}

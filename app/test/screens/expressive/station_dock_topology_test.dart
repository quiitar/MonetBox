import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
final _plate = find.byKey(const ValueKey('home-dock-active-pill'));

List<bool> _plateMask(WidgetTester tester, TextDirection direction) {
  final decoration = tester.widget<DecoratedBox>(_plate).decoration;
  final size = tester.getSize(_plate);
  final path = decoration.getClipPath(Offset.zero & size, direction);
  return [
    for (var y = 0; y < 24; y++)
      for (var x = 0; x < 24; x++)
        path.contains(
          Offset((x + .5) * size.width / 24, (y + .5) * size.height / 24),
        ),
  ];
}

Widget _dock({
  required int index,
  required bool routes,
  TextDirection direction = TextDirection.ltr,
  ValueChanged<int>? onSelect,
}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  home: Directionality(
    textDirection: direction,
    child: Scaffold(
      body: const SizedBox.shrink(),
      bottomNavigationBar: ExpressiveBottomDock(
        index: index,
        includeRoutes: routes,
        showUnreadBadge: false,
        onSelect: onSelect ?? (_) {},
      ),
    ),
  ),
);

void _assertTargets(WidgetTester tester, int count) {
  for (var index = 0; index < count; index++) {
    final target = _tab(index);
    expect(target.hitTestable(), findsOneWidget);
    expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
  }
}

void main() {
  testWidgets(
    'changing four stations to three during transit snaps to Settings',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_dock(index: 3, routes: true));
      await tester.pumpAndSettle();
      final fourStationSettings = _plateMask(tester, TextDirection.ltr);
      await tester.pumpWidget(_dock(index: 0, routes: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_dock(index: 3, routes: true));
      await tester.pump(const Duration(milliseconds: 48));
      expect(
        tester.getCenter(_plate).dx,
        allOf(
          greaterThan(tester.getCenter(_tab(0)).dx + 1),
          lessThan(tester.getCenter(_tab(3)).dx - 1),
        ),
        reason: 'Ensure the topology changes with the plate still in transit.',
      );

      await tester.pumpWidget(_dock(index: 2, routes: false));
      expect(_tab(3), findsNothing);
      expect(_plate, findsOneWidget);
      expect(
        tester.getCenter(_plate).dx,
        closeTo(tester.getCenter(_tab(2)).dx, .01),
      );
      expect(tester.getSize(_plate), const Size(44, 42));
      expect(
        _plateMask(tester, TextDirection.ltr),
        orderedEquals(fourStationSettings),
        reason:
            'Settings retains its own shape rather than the old Routes index shape.',
      );
      _assertTargets(tester, 3);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('resize and RTL change during transit use current dock bounds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_dock(index: 0, routes: true));
    await tester.pumpWidget(_dock(index: 3, routes: true));
    await tester.pump(const Duration(milliseconds: 48));
    expect(
      tester.getCenter(_plate).dx,
      allOf(
        greaterThan(tester.getCenter(_tab(0)).dx + 1),
        lessThan(tester.getCenter(_tab(3)).dx - 1),
      ),
    );

    tester.view.physicalSize = const Size(320, 680);
    await tester.pumpWidget(
      _dock(index: 3, routes: true, direction: TextDirection.rtl),
    );
    final dockRect = tester.getRect(
      find.byKey(const ValueKey('home-floating-dock')),
    );
    final targets = [
      for (var index = 0; index < 4; index++) tester.getRect(_tab(index)),
    ];
    expect(targets[0].center.dx, greaterThan(targets[3].center.dx));

    // Retarget once more while the current layout is mirrored and narrower.
    await tester.pumpWidget(
      _dock(index: 1, routes: true, direction: TextDirection.rtl),
    );
    for (var frame = 0; frame < 20; frame++) {
      final markRect = tester.getRect(_plate);
      expect(markRect.left, greaterThanOrEqualTo(dockRect.left));
      expect(markRect.right, lessThanOrEqualTo(dockRect.right));
      for (var index = 0; index < 4; index++) {
        expect(tester.getRect(_tab(index)), targets[index]);
      }
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(tester.getCenter(_plate).dx, closeTo(targets[1].center.dx, .01));
    _assertTargets(tester, 4);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('travelling plate never intercepts or duplicates a tab tap', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final calls = <int>[];
    Future<void> show(int index) => tester.pumpWidget(
      _dock(index: index, routes: true, onSelect: calls.add),
    );

    await show(0);
    await tester.tap(_tab(3));
    expect(calls, [3]);
    await show(3);

    // Visual plate still sits at Home on the first frame; logical Settings
    // is already selected. A tap through the decorative plate must reach
    // exactly the real Home action, rather than a second plate action.
    expect(_plate.hitTestable(), findsNothing);
    expect(
      tester.getCenter(_plate).dx,
      closeTo(tester.getCenter(_tab(0)).dx, .01),
    );
    await tester.tapAt(tester.getCenter(_plate));
    expect(calls, [3, 0]);

    await show(0);
    await tester.pumpAndSettle();
    expect(_plate.hitTestable(), findsNothing);
    await tester.tapAt(tester.getCenter(_plate));
    expect(calls, [3, 0], reason: 'Already-selected Home is a no-op.');
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}

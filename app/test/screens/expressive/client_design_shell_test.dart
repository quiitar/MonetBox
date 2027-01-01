import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _tab(int index) => find.byKey(ValueKey('home-tab-$index'));
final _marker = find.byKey(const ValueKey('home-dock-active-pill'));
final _dock = find.byKey(const ValueKey('home-floating-dock'));

ThemeData _theme(HomeDesign design) {
  final theme = expressiveTheme(brightness: Brightness.light);
  return projectClientDesign(theme, design);
}

Widget _app({
  required HomeDesign design,
  required int index,
  required ValueChanged<int> onSelect,
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
  bool reduce = true,
}) => MaterialApp(
  theme: _theme(design),
  themeAnimationDuration: Duration.zero,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduce),
    child: Directionality(textDirection: direction, child: child!),
  ),
  home: Scaffold(
    body: const SizedBox.shrink(),
    bottomNavigationBar: ExpressiveBottomDock(
      index: index,
      includeRoutes: true,
      showUnreadBadge: false,
      onSelect: onSelect,
    ),
  ),
);

void main() {
  testWidgets('new designs alter the dock footprint instead of recoloring it', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final footprints = <(Size, Size)>{};
    for (final design in HomeDesign.values) {
      await tester.pumpWidget(_app(design: design, index: 0, onSelect: (_) {}));
      await tester.pumpAndSettle();
      final footprint = (tester.getSize(_dock), tester.getSize(_marker));
      if (design.isLegacy) {
        expect(footprint.$2, const Size(44, 42));
      } else {
        footprints.add(footprint);
      }
      expect(_marker, findsOneWidget);
      expect(_marker.hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    }
    expect(footprints, hasLength(3));
  });

  testWidgets('Atlas uses a top rule instead of a filled glyph plate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(design: HomeDesign.editorial, index: 0, onSelect: (_) {}),
    );
    await tester.pumpAndSettle();
    final marker = tester.getRect(_marker);
    final glyph = tester.getRect(
      find.byKey(const ValueKey('home-dock-icon-0')),
    );
    expect(marker.height, lessThanOrEqualTo(4));
    expect(marker.bottom, lessThanOrEqualTo(glyph.top));
    expect(tester.getSize(_tab(0)).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('each design preserves compact RTL target bounds and icons', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 680);
    addTearDown(tester.view.reset);
    for (final design in HomeDesign.values) {
      final calls = <int>[];
      await tester.pumpWidget(
        _app(
          design: design,
          index: 0,
          onSelect: calls.add,
          scale: 1.7,
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      final targets = [for (var i = 0; i < 4; i++) tester.getRect(_tab(i))];
      expect(targets[0].center.dx, greaterThan(targets[3].center.dx));
      // Four stable independent ≥48dp targets; stock icons retained.
      const expected = [
        Icons.home_rounded,
        Icons.dns_outlined,
        Icons.alt_route_outlined,
        Icons.settings_outlined,
      ];
      for (var i = 0; i < 4; i++) {
        expect(targets[i].width, greaterThanOrEqualTo(48));
        expect(targets[i].height, greaterThanOrEqualTo(48));
        expect(
          tester.widget<Icon>(find.byKey(ValueKey('home-dock-icon-$i'))).icon,
          expected[i],
        );
      }
      // Decorative plate must never intercept taps or duplicate events.
      await tester.tap(_tab(2));
      expect(calls, [2]);
      await tester.pumpWidget(
        _app(
          design: design,
          index: 2,
          onSelect: calls.add,
          scale: 1.7,
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(_marker).dx, closeTo(targets[2].center.dx, .01));
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'design changes in transit snap without stale contours and reduced motion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          design: HomeDesign.instrument,
          index: 0,
          onSelect: (_) {},
          reduce: false,
        ),
      );
      await tester.pumpWidget(
        _app(
          design: HomeDesign.instrument,
          index: 3,
          onSelect: (_) {},
          reduce: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 48));
      expect(
        tester.getCenter(_marker).dx,
        allOf(
          greaterThan(tester.getCenter(_tab(0)).dx),
          lessThan(tester.getCenter(_tab(3)).dx),
        ),
      );
      await tester.pumpWidget(
        _app(
          design: HomeDesign.editorial,
          index: 3,
          onSelect: (_) {},
          reduce: false,
        ),
      );
      expect(
        tester.getCenter(_marker).dx,
        closeTo(tester.getCenter(_tab(3)).dx, .01),
      );
      expect(tester.getSize(_marker), const Size(48, 3));
      await tester.pumpWidget(
        _app(
          design: HomeDesign.editorial,
          index: 1,
          onSelect: (_) {},
          reduce: true,
        ),
      );
      expect(
        tester.getCenter(_marker).dx,
        closeTo(tester.getCenter(_tab(1)).dx, .01),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}

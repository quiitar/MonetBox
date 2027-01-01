import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/routes_workspace_screen.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

void main() {
  testWidgets('Mosaic routes use a real two-column navigation group', (
    tester,
  ) async {
    final opened = <RoutesWorkspaceTarget>[];
    await _pump(tester, HomeDesign.mosaic, const Size(420, 900), 1, opened);
    final directions = find.byKey(const ValueKey('routes-directions'));
    final rules = find.byKey(const ValueKey('routes-rules'));
    expect(directions, findsOneWidget);
    expect(rules, findsOneWidget);
    expect(tester.getTopLeft(directions).dy, tester.getTopLeft(rules).dy);
    expect(
      tester.getTopLeft(directions).dx,
      lessThan(tester.getTopLeft(rules).dx),
    );
    await tester.tap(rules);
    expect(opened, [RoutesWorkspaceTarget.rules]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mosaic navigation falls back without shrinking large text', (
    tester,
  ) async {
    final opened = <RoutesWorkspaceTarget>[];
    await _pump(tester, HomeDesign.mosaic, const Size(320, 680), 1.7, opened);
    final directions = find.byKey(const ValueKey('routes-directions'));
    final rules = find.byKey(const ValueKey('routes-rules'));
    expect(tester.getTopLeft(directions).dx, tester.getTopLeft(rules).dx);
    expect(
      tester.getTopLeft(directions).dy,
      lessThan(tester.getTopLeft(rules).dy),
    );
    await tester.ensureVisible(rules);
    await tester.pumpAndSettle();
    await tester.tap(rules);
    expect(opened, [RoutesWorkspaceTarget.rules]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Default and Signal retain the existing vertical route order', (
    tester,
  ) async {
    for (final design in [HomeDesign.standard, HomeDesign.signal]) {
      await _pump(tester, design, const Size(420, 900), 1, []);
      final directions = find.byKey(const ValueKey('routes-directions'));
      final rules = find.byKey(const ValueKey('routes-rules'));
      expect(tester.getTopLeft(directions).dx, tester.getTopLeft(rules).dx);
      expect(
        tester.getTopLeft(directions).dy,
        lessThan(tester.getTopLeft(rules).dy),
      );
      expect(tester.takeException(), isNull);
    }
  });
}

Future<void> _pump(
  WidgetTester tester,
  HomeDesign design,
  Size size,
  double scale,
  List<RoutesWorkspaceTarget> opened,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final theme = expressiveTheme(brightness: Brightness.light);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme.copyWith(
        extensions: [...theme.extensions.values, ClientDesign(design)],
      ),
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: navigator!,
      ),
      home: Scaffold(
        body: ListView(
          children: [
            RoutesWorkspaceContent(modeLabel: 'VPN only', onOpen: opened.add),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

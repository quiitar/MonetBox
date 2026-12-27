import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/tunnel_status.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Widget _heroHarness(TunnelStatus status, {bool reduced = false}) {
  final busy =
      status == TunnelStatus.connecting || status == TunnelStatus.stopping;
  return MaterialApp(
    theme: expressiveTheme(brightness: Brightness.dark),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(1.7),
        disableAnimations: reduced,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: ExpressiveVpnButton(
          active: status == TunnelStatus.connected,
          transitioning: busy,
          disconnecting: status == TunnelStatus.stopping,
          label: status.label(),
          icon: status.isUp ? Icons.shield : Icons.power_settings_new,
          onPressed: busy ? null : () {},
        ),
      ),
    ),
  );
}

// Inspect the contour Flutter actually clips and paints, not private progress
// values. A radial sample measures circle, rounded triangle, cookie and square
// unambiguously without relying on raster antialiasing or a golden screenshot.
List<double> _radii(WidgetTester tester) {
  final clip = find
      .descendant(
        of: find.byKey(const ValueKey('expressive-vpn-button')),
        matching: find.byType(ClipPath),
      )
      .first;
  final size = tester.getSize(clip);
  final center = size.center(Offset.zero);
  final path = tester.widget<ClipPath>(clip).clipper!.getClip(size);
  return [
    for (var i = 0; i < 48; i++)
      () {
        final angle = i * 2 * math.pi / 48;
        final direction = Offset(math.cos(angle), math.sin(angle));
        var lo = 0.0;
        var hi = size.longestSide;
        for (var j = 0; j < 20; j++) {
          final mid = (lo + hi) / 2;
          if (path.contains(center + direction * mid)) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        return lo;
      }(),
  ];
}

void _expectCircle(List<double> radii) {
  expect(radii.reduce(math.max) - radii.reduce(math.min), lessThan(1.0));
}

void _expectTriangle(List<double> radii) {
  // Forward-rounded vertex vs the opposite side.
  expect(radii[0] - radii[24], greaterThan(14));
  expect(radii[16], closeTo(radii[0], 1));
  expect(radii[32], closeTo(radii[0], 1));
}

void _expectFlower(List<double> radii) {
  expect(radii[0], closeTo(radii[24], 1));
  expect(radii[0] - radii[3], greaterThan(7));
  expect(radii[6], closeTo(radii[0], 1));
}

void _expectUnchanged(List<double> before, List<double> after) {
  for (var i = 0; i < before.length; i++) {
    expect(after[i], closeTo(before[i], .3));
  }
}

void main() {
  testWidgets('confirmed power-on and direct power-off pass distinct shapes', (
    tester,
  ) async {
    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    _expectCircle(_radii(tester));
    await tester.pumpWidget(_heroHarness(TunnelStatus.connected));
    expect(find.text(TunnelStatus.connected.label()), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 176));
    _expectTriangle(_radii(tester));
    await tester.pumpAndSettle();
    final flower = _radii(tester);
    _expectFlower(flower);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 2));
    _expectUnchanged(flower, _radii(tester));

    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    expect(find.text(TunnelStatus.disconnected.label()), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 176));
    final roundedSquare = _radii(tester);
    expect(roundedSquare[6] - roundedSquare[0], greaterThan(9));
    expect(roundedSquare[0], closeTo(roundedSquare[12], 1));
    await tester.pumpAndSettle();
    _expectCircle(_radii(tester));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pending connection stays triangular and cancellation never blooms',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final pending = _radii(tester);
      _expectTriangle(pending);
      expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      _expectTriangle(_radii(tester));

      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      _expectUnchanged(pending, _radii(tester));
      await tester.pumpAndSettle();
      _expectCircle(_radii(tester));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets('rapid reversal keeps the contour and reduced motion snaps', (
    tester,
  ) async {
    await tester.pumpWidget(_heroHarness(TunnelStatus.connected));
    await tester.pumpWidget(_heroHarness(TunnelStatus.stopping));
    await tester.pump(const Duration(milliseconds: 95));
    final releasing = _radii(tester);
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    _expectUnchanged(releasing, _radii(tester));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(
      _heroHarness(TunnelStatus.connecting, reduced: true),
    );
    _expectTriangle(_radii(tester));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(
      _heroHarness(TunnelStatus.connected, reduced: true),
    );
    _expectFlower(_radii(tester));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(
      _heroHarness(TunnelStatus.disconnected, reduced: true),
    );
    _expectCircle(_radii(tester));
    expect(tester.takeException(), isNull);
  });

  testWidgets('VPN hero fits 320dp / 1.7× and idles only at rest', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var presses = 0;
    Widget harness(TunnelStatus status, {bool reduced = false}) {
      final busy =
          status == TunnelStatus.connecting || status == TunnelStatus.stopping;
      return MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: reduced,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: ExpressiveVpnButton(
              active: status == TunnelStatus.connected,
              transitioning: busy,
              disconnecting: status == TunnelStatus.stopping,
              label: status.label(),
              icon: status.isUp ? Icons.shield : Icons.power_settings_new,
              onPressed: busy ? null : () => presses++,
            ),
          ),
        ),
      );
    }

    final hero = find.byKey(const ValueKey('expressive-vpn-button'));
    await tester.pumpWidget(harness(TunnelStatus.disconnected));
    expect(tester.getSize(hero).width, inInclusiveRange(170, 200));
    expect(tester.getSize(hero).height, tester.getSize(hero).width);
    final motion = find.byKey(const ValueKey('vpn-hero-motion-transform'));
    double scale() => tester.widget<Transform>(motion).transform.storage[0];
    final gesture = await tester.startGesture(tester.getCenter(hero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 75));
    expect(scale(), lessThan(.99));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, .01));
    expect(presses, 1);

    await tester.pumpWidget(harness(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
    final beforeConfirmation = scale();
    await tester.pumpWidget(harness(TunnelStatus.connected));
    expect(
      scale(),
      closeTo(beforeConfirmation, .015),
      reason:
          'Confirmation should inject velocity, not jump to a larger scale.',
    );

    for (final status in [
      TunnelStatus.connected,
      TunnelStatus.stopping,
      TunnelStatus.disconnected,
    ]) {
      await tester.pumpWidget(harness(status));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      expect(find.text(status.label()), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(harness(TunnelStatus.connecting, reduced: true));
    expect(await tester.pumpAndSettle(), lessThanOrEqualTo(2));
    await tester.tap(hero);
    expect(presses, 1);
    expect(tester.takeException(), isNull);
  });
}

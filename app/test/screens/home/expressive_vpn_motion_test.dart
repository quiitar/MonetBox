import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/tunnel_status.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Widget _heroHarness(
  TunnelStatus status, {
  bool reduced = false,
  bool ticking = true,
  VoidCallback? onPress,
  bool allowPendingAction = false,
  double textScale = 1.7,
}) {
  final busy =
      status == TunnelStatus.connecting || status == TunnelStatus.stopping;
  return MaterialApp(
    theme: expressiveTheme(brightness: Brightness.dark),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: reduced,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: TickerMode(
          enabled: ticking,
          child: ExpressiveVpnButton(
            active: status == TunnelStatus.connected,
            transitioning: busy,
            disconnecting: status == TunnelStatus.stopping,
            label: status.label(),
            icon: status.isUp ? Icons.shield : Icons.power_settings_new,
            onPressed: !busy || allowPendingAction ? onPress ?? () {} : null,
          ),
        ),
      ),
    ),
  );
}

// Inspect the contour Flutter actually clips and paints, not private progress
// values. A radial sample measures squircle, rounded triangle, cookie and square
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

void _expectSquircle(List<double> radii) {
  final difference = radii.reduce(math.max) - radii.reduce(math.min);
  expect(difference, inInclusiveRange(4.0, 10.0));
  expect(radii[0], closeTo(radii[12], 1));
  expect(radii[0], closeTo(radii[24], 1));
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

// The third angular Fourier harmonic isolates the rounded triangle from the
// squircle/cookie during the morph. This measures the actual visible clip,
// not the private angle controller.
double _triangleOrientation(List<double> radii) {
  var x = 0.0;
  var y = 0.0;
  for (var i = 0; i < radii.length; i++) {
    final t = i * 2 * math.pi / radii.length;
    x += radii[i] * math.cos(3 * t);
    y += radii[i] * math.sin(3 * t);
  }
  return math.atan2(y, x) / 3;
}

double _triangleDistance(double a, double b) {
  final period = 2 * math.pi / 3;
  final delta = (a - b).abs() % period;
  return math.min(delta, period - delta);
}

void main() {
  final hero = find.byKey(const ValueKey('expressive-vpn-button'));
  final motion = find.byKey(const ValueKey('vpn-hero-motion-transform'));
  double scale(WidgetTester tester) =>
      tester.widget<Transform>(motion).transform.storage[0];

  for (final interval in [
    const Duration(microseconds: 16667),
    const Duration(microseconds: 8333),
  ]) {
    testWidgets(
      'visible orbit moves the actual contour while M stays upright at ${interval.inMicroseconds}us',
      (tester) async {
        await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
        await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
        await tester.pump();
        final firstFrames = (120000 / interval.inMicroseconds).round();
        final secondFrames = (100000 / interval.inMicroseconds).round();
        for (var i = 0; i < firstFrames; i++) {
          await tester.pump(interval);
        }
        final first = _triangleOrientation(_radii(tester));
        for (var i = 0; i < secondFrames; i++) {
          await tester.pump(interval);
        }
        final second = _triangleOrientation(_radii(tester));
        expect(
          _triangleDistance(first, second),
          greaterThan(.12),
          reason:
              'The Zefir-inspired angular travel must be visibly distinct from a static morph.',
        );
        final mark = find.byKey(const ValueKey('vpn-route-monogram'));
        final transform = tester
            .renderObject<RenderBox>(mark)
            .getTransformTo(null);
        expect(transform.storage[1], closeTo(0, .0001));
        expect(transform.storage[4], closeTo(0, .0001));
        expect(
          (tester.widget<CustomPaint>(mark).painter as dynamic).connected,
          false,
        );
        expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(tester.binding.hasScheduledFrame, isFalse);
        _expectTriangle(_radii(tester));
      },
    );
  }

  testWidgets(
    'rapid native reversals retain angular contour continuity and truthful M',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      final pending = _radii(tester);
      await tester.pumpWidget(_heroHarness(TunnelStatus.connected));
      _expectUnchanged(pending, _radii(tester));
      final mark = find.byKey(const ValueKey('vpn-route-monogram'));
      expect(
        (tester.widget<CustomPaint>(mark).painter as dynamic).connected,
        true,
      );
      expect(find.text(TunnelStatus.connected.label()), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 65));
      final engaging = _radii(tester);
      await tester.pumpWidget(_heroHarness(TunnelStatus.stopping));
      _expectUnchanged(engaging, _radii(tester));
      expect(
        (tester.widget<CustomPaint>(mark).painter as dynamic).connected,
        false,
      );
      expect(find.text(TunnelStatus.stopping.label()), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 90));
      final releasing = _radii(tester);
      await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
      _expectUnchanged(releasing, _radii(tester));
      expect(
        (tester.widget<CustomPaint>(mark).painter as dynamic).connected,
        false,
      );

      await tester.pumpWidget(
        _heroHarness(TunnelStatus.disconnected, reduced: true),
      );
      _expectSquircle(_radii(tester));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('one pending breath ends; waiting remains actionable and still', (
    tester,
  ) async {
    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(scale(tester), greaterThan(1));
    await tester.pump(const Duration(milliseconds: 1850));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(scale(tester), closeTo(1, .0001));
    expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(scale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a fixed hit region works across changing painted silhouettes', (
    tester,
  ) async {
    var taps = 0;
    Widget harness(TunnelStatus status) =>
        _heroHarness(status, onPress: () => taps++, allowPendingAction: true);
    await tester.pumpWidget(harness(TunnelStatus.disconnected));
    expect(hero.hitTestable(), findsOneWidget);
    final point = tester.getCenter(hero) + const Offset(-78, 0);
    await tester.tapAt(point);
    await tester.pumpWidget(harness(TunnelStatus.connecting));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(point);
    expect(
      taps,
      2,
      reason:
          'A corner clipped by the moving contour must not lose its action.',
    );
    expect(tester.getCenter(hero), point + const Offset(78, 0));
  });

  testWidgets(
    'modal coverage parks pending motion and reveal never restarts it',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final context = tester.element(hero);
      final modal = showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle(
        const Duration(milliseconds: 16),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 1),
      );
      expect(scale(tester), 1);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await modal;
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(scale(tester), 1);
    },
  );

  testWidgets('offstage and background park; resume never replays decoration', (
    tester,
  ) async {
    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(
      _heroHarness(TunnelStatus.connecting, ticking: false),
    );
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(scale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('an accepted local start confirms once within scale limits', (
    tester,
  ) async {
    var status = TunnelStatus.disconnected;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              return Center(
                child: ExpressiveVpnButton(
                  label: status.label(),
                  icon: status.isUp ? Icons.shield : Icons.power_settings_new,
                  active: status == TunnelStatus.connected,
                  transitioning: status == TunnelStatus.connecting,
                  onPressed: status == TunnelStatus.disconnected
                      ? () => change(() => status = TunnelStatus.connecting)
                      : null,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(hero);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(status, TunnelStatus.connecting);
    expect(scale(tester), 1);
    change(() => status = TunnelStatus.connected);
    await tester.pump();
    var peak = 1.0;
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      peak = math.max(peak, scale(tester));
    }
    expect(peak, greaterThan(1.004));
    expect(peak, lessThanOrEqualTo(1.035));
    await tester.pumpAndSettle();
    expect(scale(tester), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'compact contour leaves full-scaled caption room on 320dp phone',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const action = 'Отключить';
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.7),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: ExpressiveVpnButton(
                  label: action,
                  icon: Icons.verified_user_outlined,
                  active: true,
                  transitioning: false,
                  size: 148,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final contour = find.byKey(const ValueKey('vpn-hero-shape'));
      final label = find.text(action);
      final style = tester.widget<Text>(label).style!;
      final painter = TextPainter(
        text: TextSpan(text: action, style: style),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(1.7),
      )..layout(maxWidth: tester.getSize(label).width);
      expect(tester.getSize(contour), const Size(148, 148));
      expect(tester.getCenter(contour).dx, 160);
      expect(painter.computeLineMetrics(), hasLength(1));
      painter.dispose();
      expect(hero.hitTestable(), findsOneWidget);
      expect(tester.getSize(hero).width, greaterThan(148));
      expect(tester.getSize(hero).width, lessThanOrEqualTo(288));
    },
  );

  testWidgets(
    'external connection does not replay a local confirmation pulse',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      await tester.pumpWidget(_heroHarness(TunnelStatus.connected));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(scale(tester), closeTo(1, .0001));
      }
    },
  );

  testWidgets(
    'hero foreground and painted surface keep readable contrast on every sampled frame',
    (tester) async {
      await tester.pumpWidget(
        _heroHarness(TunnelStatus.disconnected, textScale: 1),
      );
      await tester.pumpWidget(
        _heroHarness(TunnelStatus.connected, textScale: 1),
      );
      await tester.pump();
      for (var frame = 0; frame < 16; frame++) {
        final painter =
            tester
                    .widget<CustomPaint>(
                      find
                          .descendant(
                            of: hero,
                            matching: find.byType(CustomPaint),
                          )
                          .first,
                    )
                    .painter
                as dynamic;
        final background = painter.background as Color;
        final text = tester.widget<Text>(
          find.text(TunnelStatus.connected.label()),
        );
        final mark = find.byKey(const ValueKey('vpn-route-monogram'));
        final fg = mark.evaluate().isEmpty
            ? text.style!.color!
            : (tester.widget<CustomPaint>(mark).painter as dynamic).ink
                  as Color;
        final a = background.computeLuminance();
        final b = fg.computeLuminance();
        expect(
          (math.max(a, b) + .05) / (math.min(a, b) + .05),
          greaterThanOrEqualTo(4.5),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byKey(const ValueKey('vpn-route-monogram')), findsOneWidget);
    },
  );

  testWidgets(
    'hero action preserves full text scale rather than fitting down',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      final label = find.text(TunnelStatus.disconnected.label());
      expect(label, findsOneWidget);
      expect(
        find.ancestor(of: label, matching: find.byType(FittedBox)),
        findsNothing,
      );
    },
  );

  testWidgets('actual starting, connected and stopping have distinct shapes', (
    tester,
  ) async {
    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    _expectSquircle(_radii(tester));
    await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
    expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    _expectTriangle(_radii(tester));
    await tester.pumpWidget(_heroHarness(TunnelStatus.connected));
    expect(find.text(TunnelStatus.connected.label()), findsOneWidget);
    await tester.pumpAndSettle();
    final flower = _radii(tester);
    _expectFlower(flower);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(seconds: 2));
    _expectUnchanged(flower, _radii(tester));

    await tester.pumpWidget(_heroHarness(TunnelStatus.stopping));
    expect(find.text(TunnelStatus.stopping.label()), findsOneWidget);
    await tester.pumpAndSettle();
    final roundedSquare = _radii(tester);
    expect(roundedSquare[6] - roundedSquare[0], greaterThan(9));
    expect(roundedSquare[0], closeTo(roundedSquare[12], 1));
    await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
    expect(find.text(TunnelStatus.disconnected.label()), findsOneWidget);
    await tester.pumpAndSettle();
    _expectSquircle(_radii(tester));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pending connection stays triangular and cancellation never blooms',
    (tester) async {
      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      await tester.pumpWidget(_heroHarness(TunnelStatus.connecting));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text(TunnelStatus.connecting.label()), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      final pending = _radii(tester);
      _expectTriangle(pending);

      await tester.pumpWidget(_heroHarness(TunnelStatus.disconnected));
      _expectUnchanged(pending, _radii(tester));
      await tester.pumpAndSettle();
      _expectSquircle(_radii(tester));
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
    _expectSquircle(_radii(tester));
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
    final contour = find.byKey(const ValueKey('vpn-hero-shape'));
    expect(tester.getSize(contour).width, inInclusiveRange(170, 200));
    expect(tester.getSize(contour).height, tester.getSize(contour).width);
    expect(
      tester.getSize(hero).width,
      greaterThanOrEqualTo(tester.getSize(contour).width),
    );
    expect(hero.hitTestable(), findsOneWidget);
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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/home/widgets/signal_hero_geometry.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

const _heroKey = ValueKey('expressive-vpn-button');
const _paintKey = ValueKey('signal-hero-shape');
const _routeKey = ValueKey('signal-test-route');
const _trafficKey = ValueKey('signal-test-traffic');

Widget _app(
  HomeState state, {
  bool signal = true,
  bool reduce = false,
  bool ticking = true,
  bool empty = false,
  bool rtl = false,
  double scale = 1,
  Brightness brightness = Brightness.dark,
  bool amoled = false,
  String? checking,
  bool preparing = false,
  VpnHeroActionCallback? onAction,
  VoidCallback? onDiagnostics,
  Widget? notices,
}) => MaterialApp(
  theme: expressiveTheme(brightness: brightness, amoled: amoled),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
    child: Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: child!,
    ),
  ),
  home: Scaffold(
    body: TickerMode(
      enabled: ticking,
      child: VpnDashboardView(
        signal: signal,
        state: state,
        needsServer: empty,
        checkingLabel: checking,
        preparing: preparing,
        onToggle: () {},
        onHeroAction: onAction,
        onOpenDiagnostics: onDiagnostics,
        headerAction: const SizedBox(width: 48, height: 48),
        route: const SizedBox(key: _routeKey, height: 74),
        traffic: state.tunnelUp
            ? const SizedBox(key: _trafficKey, height: 72)
            : null,
        notices: notices,
      ),
    ),
  ),
);

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

SignalHeroPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(find.byKey(_paintKey)).painter!
        as SignalHeroPainter;

List<Offset> _outline(WidgetTester tester) =>
    _samples(_painter(tester).outline(tester.getSize(find.byKey(_paintKey))));

List<Offset> _samples(Path path) {
  final metric = path.computeMetrics().single;
  return [
    for (var i = 0; i < 32; i++)
      metric.getTangentForOffset(metric.length * i / 32)!.position,
  ];
}

double _change(List<Offset> a, List<Offset> b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += (a[i] - b[i]).distance;
  }
  return sum / a.length;
}

void main() {
  testWidgets(
    'Russian Signal verbs stay whole at 360dp / 125% with actual Onest',
    (tester) async {
      _phone(tester, const Size(360, 760));
      await tester.runAsync(() async {
        final font = FontLoader('Onest');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await font.load();
        await LocaleController.I.bootstrap('ru');
      });
      addTearDown(() => LocaleController.I.bootstrap('en'));
      Size? previous;
      for (final state in [
        HomeState(),
        HomeState(tunnel: TunnelStatus.connected),
        HomeState(tunnel: TunnelStatus.connecting),
        HomeState(tunnel: TunnelStatus.stopping),
      ]) {
        await tester.pumpWidget(_app(state, reduce: true, scale: 1.25));
        for (final key in ['Connect', 'Disconnect', 'Wait', 'Stopping…']) {
          final label = getLocalText.s(key);
          final finder = find.descendant(
            of: find.byKey(_heroKey),
            matching: find.text(label),
          );
          if (finder.evaluate().isEmpty) continue;
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: label.length),
          );
          expect(
            boxes.map((box) => box.top).toSet().length,
            1,
            reason:
                'Keep $label on one visual line when using the stacked layout.',
          );
        }
        // The chosen horizontal/stacked composition cannot flip each time
        // the native action changes. Height can vary with legitimate wrapping.
        final icon = tester.getSize(
          find.byKey(const ValueKey('signal-hero-icon')),
        );
        if (previous != null) expect(icon, previous);
        previous = icon;
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Signal is opt-in: default hero stays square', (tester) async {
    _phone(tester, const Size(400, 840));
    await tester.pumpWidget(_app(HomeState(), signal: false, reduce: true));
    expect(find.byKey(_paintKey), findsNothing);
    final old = tester.getSize(find.byKey(const ValueKey('vpn-hero-shape')));
    expect(old.width, old.height);
    await tester.pumpWidget(_app(HomeState(), reduce: true));
    expect(find.byKey(_paintKey), findsOneWidget);
    final size = tester.getSize(find.byKey(_paintKey));
    expect(size.width, greaterThan(size.height * 1.6));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Signal puts truthful status and uptime above the action; route precedes telemetry',
    (tester) async {
      _phone(tester, const Size(400, 840));
      await tester.pumpWidget(
        _app(
          HomeState(
            tunnel: TunnelStatus.connected,
            connectedSince: DateTime.now(),
            activeInGroup: 'Tallinn',
          ),
          reduce: true,
        ),
      );
      final status = find.text(TunnelStatus.connected.label());
      final hero = find.byKey(_heroKey);
      expect(
        tester.getBottomLeft(status).dy,
        lessThan(tester.getTopLeft(hero).dy),
      );
      expect(
        tester.getBottomLeft(find.byKey(const ValueKey('vpn-uptime'))).dy,
        lessThan(tester.getTopLeft(hero).dy),
      );
      expect(
        tester.getTopLeft(find.byKey(_routeKey)).dy,
        greaterThan(tester.getBottomLeft(hero).dy),
      );
      expect(
        tester.getTopLeft(find.byKey(_trafficKey)).dy,
        greaterThan(tester.getBottomLeft(find.byKey(_routeKey)).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visible breathing changes geometry slowly but not action or text bounds',
    (tester) async {
      _phone(tester, const Size(400, 840));
      final state = HomeState(tunnel: TunnelStatus.connected);
      await tester.pumpWidget(_app(state));
      await tester.pump();
      final rect = tester.getRect(find.byKey(_heroKey));
      final caption = tester.getRect(find.text('Disconnect'));
      final first = _outline(tester);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_change(first, _outline(tester)), lessThan(1.0));
      await tester.pump(const Duration(seconds: 3));
      expect(_change(first, _outline(tester)), greaterThan(1.0));
      expect(tester.getRect(find.byKey(_heroKey)), rect);
      expect(tester.getRect(find.text('Disconnect')), caption);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(_app(state, ticking: false));
      final parked = _outline(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(_change(parked, _outline(tester)), closeTo(0, .001));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'Signal movement is visible within one second and parks on reduced motion',
    (tester) async {
      _phone(tester, const Size(400, 840));
      final state = HomeState(tunnel: TunnelStatus.connected);
      await tester.pumpWidget(_app(state));
      await tester.pump();
      final first = _outline(tester);
      final phase = _painter(tester).phase.value;
      final hero = tester.getRect(find.byKey(_heroKey));
      final caption = tester.getRect(find.text('Disconnect'));
      await tester.pump(const Duration(seconds: 1));
      final phaseDelta = (_painter(tester).phase.value - phase + 1) % 1;
      expect(phaseDelta, inInclusiveRange(.105, .118));
      expect(_change(first, _outline(tester)), greaterThan(2.4));
      expect(tester.getRect(find.byKey(_heroKey)), hero);
      expect(tester.getRect(find.text('Disconnect')), caption);

      await tester.pumpWidget(_app(state, reduce: true));
      await tester.pumpAndSettle();
      final parked = _outline(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(_change(parked, _outline(tester)), closeTo(0, .001));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'reduced motion is static and native stage reversals remain truthful',
    (tester) async {
      _phone(tester, const Size(400, 840));
      await tester.pumpWidget(_app(HomeState(), reduce: true));
      final idle = _outline(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(_change(idle, _outline(tester)), closeTo(0, .001));
      await tester.pumpWidget(
        _app(HomeState(tunnel: TunnelStatus.connecting), reduce: true),
      );
      expect(find.text('Wait'), findsOneWidget);
      final pending = _outline(tester);
      expect(_change(idle, pending), greaterThan(1));
      await tester.pumpWidget(
        _app(HomeState(tunnel: TunnelStatus.connected), reduce: true),
      );
      expect(find.text('Disconnect'), findsOneWidget);
      expect(_change(pending, _outline(tester)), greaterThan(1));
      await tester.pumpWidget(
        _app(HomeState(tunnel: TunnelStatus.stopping), reduce: true),
      );
      expect(find.text(TunnelStatus.stopping.label()), findsWidgets);
      expect(find.text('Disconnect'), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'background suspends decoration and narrow RTL at 170% stays scrollable',
    (tester) async {
      _phone(tester, const Size(320, 680));
      final state = HomeState(
        tunnel: TunnelStatus.connected,
        activeInGroup: 'Tallinn',
        connectedSince: DateTime.now(),
      );
      await tester.pumpWidget(_app(state, rtl: true, scale: 1.7));
      await tester.pump();
      final painter = _painter(tester);
      expect(
        ExpressiveMotion.contrastRatio(painter.background, painter.ink),
        greaterThanOrEqualTo(4.5),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      final parked = _outline(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(_change(parked, _outline(tester)), closeTo(0, .001));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.ensureVisible(find.byKey(_trafficKey));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        _app(
          state,
          reduce: true,
          rtl: true,
          scale: 1.7,
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scrolling fully past the Signal hero pauses its painter', (
    tester,
  ) async {
    _phone(tester, const Size(320, 500));
    final state = HomeState();
    await tester.pumpWidget(_app(state, notices: const SizedBox(height: 800)));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    final parked = _outline(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(_change(parked, _outline(tester)), closeTo(0, .001));
    expect(tester.binding.hasScheduledFrame, isFalse);
    scroll.position.jumpTo(0);
    await tester.pump();
    await tester.pump();
    final revealed = _outline(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(_change(revealed, _outline(tester)), greaterThan(1.0));
  });

  test(
    'Signal wave has greater visible excursion, is smooth and loops without a seam',
    () {
      const size = Size(288, 164);
      const frame = 1 / 540; // one 60Hz frame of the nine-second ambient cycle
      for (final direction in TextDirection.values) {
        for (final stage in [0, 1, 2, 3]) {
          SignalHeroGeometry geometry(double energy) => SignalHeroGeometry(
            starting: stage == 1 ? 1 : 0,
            connected: stage == 2 ? 1 : 0,
            stopping: stage == 3 ? 1 : 0,
            energy: energy,
            direction: direction,
          );
          final moving = geometry(1);
          final still = geometry(0);
          final initial = _samples(moving.path(size, 0));
          final quarter = _samples(moving.path(size, .25));
          expect(
            _change(initial, quarter),
            greaterThan(4.2),
            reason: 'Noticeable shoulder travel in stage $stage',
          );
          expect(
            _change(initial, _samples(moving.path(size, 1))),
            closeTo(0, .001),
          );
          final stillStart = _samples(still.path(size, 0));
          expect(
            _change(stillStart, _samples(still.path(size, .37))),
            closeTo(0, .001),
          );
          expect(
            _change(stillStart, _samples(geometry(-1).path(size, .37))),
            closeTo(0, .001),
          );
          expect(
            _change(quarter, _samples(geometry(2).path(size, .25))),
            closeTo(0, .001),
          );

          for (var i = 0; i <= 48; i++) {
            final phase = i / 48;
            final before = _samples(moving.path(size, phase));
            final after = _samples(moving.path(size, phase + frame));
            for (var j = 0; j < before.length; j++) {
              expect(
                (after[j] - before[j]).distance,
                lessThan(.6),
                reason: 'No single-frame jitter in stage $stage, phase $phase',
              );
            }
          }
        }
      }
    },
  );

  test(
    'Signal contour remains bounded and protects its central content in all stages',
    () {
      const size = Size(288, 164);
      const poses = <(double, double, double)>[
        (0, 0, 0),
        (1, 0, 0),
        (0, 1, 0),
        (0, 0, 1),
      ];
      final mixes = [
        ...poses,
        for (var a = 0; a < poses.length; a++)
          for (var b = a + 1; b < poses.length; b++)
            for (final w in [.25, .5, .75])
              (
                poses[a].$1 * (1 - w) + poses[b].$1 * w,
                poses[a].$2 * (1 - w) + poses[b].$2 * w,
                poses[a].$3 * (1 - w) + poses[b].$3 * w,
              ),
      ];
      for (final direction in TextDirection.values) {
        for (final mix in mixes) {
          final geometry = SignalHeroGeometry(
            starting: mix.$1,
            connected: mix.$2,
            stopping: mix.$3,
            energy: 1,
            direction: direction,
          );
          for (final scale in [.94, 1.0]) {
            for (var i = 0; i < 48; i++) {
              final path = geometry.path(size, i / 48, scale: scale);
              final bounds = path.getBounds();
              expect(bounds.left, greaterThanOrEqualTo(0));
              expect(bounds.top, greaterThanOrEqualTo(0));
              expect(bounds.right, lessThanOrEqualTo(size.width));
              expect(bounds.bottom, lessThanOrEqualTo(size.height));
              for (final x in [.18, .82]) {
                for (final y in [.34, .66]) {
                  expect(
                    path.contains(Offset(x * size.width, y * size.height)),
                    isTrue,
                  );
                }
              }
            }
          }
        }
      }
    },
  );

  testWidgets(
    'checking cancels, setup adds; stale pressed action cannot stop new connection',
    (tester) async {
      _phone(tester, const Size(400, 840));
      final actions = <ThemeFeedbackAction>[];
      void accepted(ThemeFeedbackAction action, bool legacy) =>
          actions.add(action);
      await tester.pumpWidget(
        _app(
          HomeState(),
          reduce: true,
          checking: 'Checking…',
          onAction: accepted,
        ),
      );
      await tester.tap(find.byKey(_heroKey));
      expect(actions, [ThemeFeedbackAction.homeCancel]);
      await tester.pumpWidget(
        _app(HomeState(), reduce: true, empty: true, onAction: accepted),
      );
      await tester.ensureVisible(find.byKey(_heroKey));
      await tester.tap(find.byKey(_heroKey));
      expect(actions.last, ThemeFeedbackAction.sourceAdd);
      await tester.pumpWidget(
        _app(HomeState(), reduce: true, onAction: accepted),
      );
      final press = await tester.startGesture(
        tester.getCenter(find.byKey(_heroKey)),
      );
      await tester.pumpWidget(
        _app(
          HomeState(tunnel: TunnelStatus.connected),
          reduce: true,
          onAction: accepted,
        ),
      );
      await press.up();
      await tester.pump();
      expect(actions.length, 2);
      await tester.tap(find.byKey(_heroKey));
      expect(actions.last, ThemeFeedbackAction.homeDisconnect);
      expect(actions.length, 3);
      await tester.pumpWidget(
        _app(
          HomeState(tunnel: TunnelStatus.unknown),
          reduce: true,
          onAction: accepted,
          onDiagnostics: () {},
        ),
      );
      await tester.tap(find.byKey(_heroKey));
      expect(actions.length, 3);
      expect(
        find.byKey(const ValueKey('home-recovery-diagnostics')),
        findsOneWidget,
      );
    },
  );
}

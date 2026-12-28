import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  testWidgets('dashboard keeps recognizable VPN actions across all states', (
    tester,
  ) async {
    Widget app(
      TunnelStatus status, {
      bool reduced = false,
      bool empty = false,
      String? checking,
    }) => MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: Scaffold(
        body: VpnDashboardView(
          state: HomeState(tunnel: status),
          needsServer: empty,
          checkingLabel: checking,
          onToggle: () {},
          headerAction: ExpressiveIconButton(
            icon: const Icon(Icons.speed),
            onPressed: () {},
          ),
          route: const SizedBox.shrink(),
        ),
      ),
    );
    final hero = find.byKey(const ValueKey('expressive-vpn-button'));
    Finder inside(IconData icon) =>
        find.descendant(of: hero, matching: find.byIcon(icon));
    await tester.pumpWidget(app(TunnelStatus.disconnected));
    expect(
      find.descendant(
        of: hero,
        matching: find.byKey(const ValueKey('vpn-route-monogram')),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(app(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.descendant(
        of: hero,
        matching: find.byKey(const ValueKey('vpn-route-monogram')),
      ),
      findsOneWidget,
    );
    expect(tester.binding.hasScheduledFrame, isTrue);
    final priorStatus = TunnelStatus.connecting.label();
    final nextStatus = TunnelStatus.connected.label();
    await tester.pumpWidget(app(TunnelStatus.connected));
    double visibility(String label) {
      final text = find.widgetWithText(WholeWordLabel, label);
      if (text.evaluate().isEmpty) return 0;
      final fades = find.ancestor(
        of: text.first,
        matching: find.byType(FadeTransition),
      );
      return fades.evaluate().isEmpty
          ? 1
          : tester.widget<FadeTransition>(fades.first).opacity.value;
    }

    for (var frame = 0; frame < 14; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        visibility(priorStatus) > .5 && visibility(nextStatus) > .5,
        isFalse,
      );
    }
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: hero,
        matching: find.byKey(const ValueKey('vpn-route-monogram')),
      ),
      findsOneWidget,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(app(TunnelStatus.stopping));
    await tester.pumpAndSettle();
    expect(inside(Icons.stop_circle_outlined), findsOneWidget);
    await tester.pumpWidget(app(TunnelStatus.disconnected, empty: true));
    await tester.pumpAndSettle();
    expect(inside(Icons.add_rounded), findsOneWidget);

    await tester.pumpWidget(
      app(TunnelStatus.disconnected, checking: 'Checking…', reduced: true),
    );
    await tester.pumpAndSettle();
    expect(inside(Icons.stop_circle_outlined), findsOneWidget);
    await tester.pumpWidget(app(TunnelStatus.connecting, reduced: true));
    expect(await tester.pumpAndSettle(), lessThanOrEqualTo(2));
    expect(
      find.descendant(
        of: hero,
        matching: find.byKey(const ValueKey('vpn-route-monogram')),
      ),
      findsOneWidget,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    expectNoLayoutException(tester);
  });

  testWidgets(
    'connection recovery offers direct diagnostics without starting a tunnel',
    (tester) async {
      var diagnostics = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: Scaffold(
            body: VpnDashboardView(
              state: HomeState(tunnel: TunnelStatus.unknown),
              onToggle: () => fail('unknown tunnel must not issue start'),
              headerAction: const SizedBox.shrink(),
              route: const SizedBox.shrink(),
              onOpenDiagnostics: () => diagnostics++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-recovery-diagnostics')));
      expect(diagnostics, 1);
    },
  );

  testWidgets('route state reflects only the confirmed native route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app(TunnelStatus tunnel, {String? route, bool reduced = false}) =>
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: child!,
          ),
          home: Scaffold(
            body: VpnDashboardView(
              state: HomeState(tunnel: tunnel, activeInGroup: route),
              onToggle: () {},
              headerAction: const SizedBox.shrink(),
              route: const ActiveRouteCard(nodeName: 'Tallinn'),
            ),
          ),
        );
    final hero = find.byKey(const ValueKey('expressive-vpn-button'));
    await tester.pumpWidget(app(TunnelStatus.disconnected));
    expect(find.byKey(const ValueKey('route-state-open')), findsOneWidget);
    final origin = tester.getTopLeft(hero);
    await tester.pumpWidget(app(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('route-state-open')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-state-confirmed')), findsNothing);
    await tester.pumpWidget(app(TunnelStatus.connected));
    expect(find.byKey(const ValueKey('route-state-open')), findsOneWidget);
    await tester.pumpWidget(app(TunnelStatus.connected, route: 'Tallinn'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-state-confirmed')), findsOneWidget);
    expect(tester.getTopLeft(hero).dy, closeTo(origin.dy, .5));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(
      app(TunnelStatus.stopping, route: 'Tallinn', reduced: true),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('route-state-open')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-state-confirmed')), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('status semantics advance at the first connected frame', (
    tester,
  ) async {
    Widget app(TunnelStatus status) => MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      home: Scaffold(
        body: VpnDashboardView(
          state: HomeState(tunnel: status),
          onToggle: status.isUp ? () {} : null,
          headerAction: const SizedBox.shrink(),
          route: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpWidget(app(TunnelStatus.connecting));
    await tester.pump(const Duration(milliseconds: 350));
    final prior = TunnelStatus.connecting.label();
    final next = TunnelStatus.connected.label();
    expect(find.bySemanticsLabel(prior), findsOneWidget);
    await tester.pumpWidget(app(TunnelStatus.connected));
    expect(find.bySemanticsLabel(prior), findsNothing);
    final current = tester.getSemantics(find.bySemanticsLabel(next));
    expect(current.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final direction in TextDirection.values) {
    testWidgets('active route reflows latency for a long name ($direction)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const name = 'Helsinki';
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.dark),
          builder: (context, child) => Directionality(
            textDirection: direction,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.7),
                disableAnimations: true,
              ),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: ActiveRouteCard(
                nodeName: '🇫🇮 $name',
                subscriptionName: 'Forward VPN',
                latency: 27,
                approximate: true,
                onSelect: () => selected++,
              ),
            ),
          ),
        ),
      );

      final label = find.text(name);
      final delay = find.text('≈27 ms');
      expect(label, findsOneWidget);
      expect(delay, findsOneWidget);
      expect(
        tester.getTopLeft(delay).dy,
        greaterThan(tester.getBottomLeft(label).dy),
      );
      // Production text must not be squeezed to the leftover upper row width.
      final fitted = find.ancestor(of: label, matching: find.byType(FittedBox));
      expect(fitted, findsNothing);
      final icon = tester.widget<Icon>(find.byIcon(Icons.chevron_right));
      expect(icon.textDirection, direction);
      await tester.tap(label);
      expect(selected, 1);
      expect(tester.takeException(), isNull);
    });
  }

  const layouts = [
    (size: Size(320, 620), scale: 1.7, locale: 'ru', reduced: false),
    (size: Size(320, 620), scale: 1.7, locale: 'ru', reduced: true),
    (size: Size(400, 800), scale: 1.0, locale: 'en', reduced: false),
  ];

  for (final layout in layouts) {
    testWidgets(
      'dashboard: setup and connected route at ${layout.size.width} dp (reduced=${layout.reduced})',
      (tester) async {
        tester.view.physicalSize = layout.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(
          () => LocaleController.I.bootstrap(layout.locale),
        );
        addTearDown(() => LocaleController.I.bootstrap('en'));
        final initialHaptics = HapticService.I.enabled;
        HapticService.I.enabled = false;
        addTearDown(() => HapticService.I.enabled = initialHaptics);

        int setupOpens = 0;
        int routeOpens = 0;
        Widget app({required bool connected, bool configured = false}) =>
            MaterialApp(
              theme: expressiveTheme(
                brightness: layout.locale == 'ru'
                    ? Brightness.dark
                    : Brightness.light,
                amoled: layout.locale == 'ru',
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(layout.scale),
                  disableAnimations: layout.reduced,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: VpnDashboardView(
                  state: HomeState(
                    tunnel: connected
                        ? TunnelStatus.connected
                        : TunnelStatus.disconnected,
                    connectedSince: connected ? DateTime.now() : null,
                    activeInGroup: connected ? 'Tallinn' : null,
                  ),
                  needsServer: !connected && !configured,
                  onToggle: () => setupOpens++,
                  headerAction: ExpressiveIconButton(
                    icon: Icon(connected ? Icons.speed : Icons.alt_route),
                    onPressed: () {},
                  ),
                  route: connected
                      ? ActiveRouteCard(
                          nodeName:
                              '🇪🇪 Tallinn · uninterrupted low-latency tunnel',
                          subscriptionName: 'Forward VPN',
                          latency: 27,
                          automatic: true,
                          onSelect: () => routeOpens++,
                        )
                      : ActiveRouteCard(
                          nodeName: configured
                              ? getLocalText.s('No active route')
                              : getLocalText.s('No server selected'),
                        ),
                  traffic: !connected
                      ? null
                      : Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 12,
                          children: const [
                            Text('↓ 104.5 MB'),
                            Text('↑ 16.3 MB'),
                          ],
                        ),
                ),
              ),
            );

        final hero = find.byKey(const ValueKey('expressive-vpn-button'));
        await tester.pumpWidget(app(connected: false));
        await tester.pumpAndSettle();
        expect(hero.hitTestable(), findsOneWidget);
        expect(find.text('MonetBox'), findsOneWidget);
        final setupGuide = find.byKey(const ValueKey('vpn-setup-guide'));
        expect(setupGuide, findsOneWidget);
        expect(find.byKey(const ValueKey('vpn-setup-heading')), findsOneWidget);
        expect(
          tester
              .widget<ExpressiveVpnButton>(find.byType(ExpressiveVpnButton))
              .size,
          lessThanOrEqualTo(160),
          reason: 'setup has a clear compact primary import affordance',
        );
        expect(find.byKey(const ValueKey('active-route-card')), findsNothing);
        expect(
          tester.getTopLeft(setupGuide).dy - tester.getBottomRight(hero).dy,
          lessThan(150),
          reason: 'Setup instruction must belong to the primary instrument.',
        );
        await tester.tap(hero);
        expect(setupOpens, 1);
        expectNoLayoutException(tester);
        await tester.pumpWidget(app(connected: false, configured: true));
        await tester.pumpAndSettle();
        expect(setupGuide, findsNothing);
        final idleHeroTop = tester.getTopLeft(hero).dy;
        if (layout.size.width >= 400) {
          final field = find.byKey(const ValueKey('vpn-route-composition'));
          final route = find.byKey(const ValueKey('active-route-card'));
          expect(field, findsOneWidget);
          expect(
            find.byKey(const ValueKey('route-state-open')),
            findsOneWidget,
          );
          expect(
            tester.getTopLeft(route).dy - tester.getBottomRight(field).dy,
            inInclusiveRange(0, 68),
            reason:
                'The current route belongs to the connection field, not a distant island.',
          );
          expect(route.hitTestable(), findsOneWidget);
        }
        expectNoLayoutException(tester);

        await tester.pumpWidget(app(connected: true));
        await tester.pumpAndSettle();
        if (layout.size.width >= 400) {
          expect(
            tester.getTopLeft(hero).dy,
            closeTo(idleHeroTop, .5),
            reason: 'Connection feedback must not move the primary target.',
          );
          expect(
            find.byKey(const ValueKey('route-state-confirmed')),
            findsOneWidget,
          );
        }
        final route = find.byKey(const ValueKey('active-route-card'));
        await tester.ensureVisible(route);
        await tester.pumpAndSettle();
        expect(route.hitTestable(), findsOneWidget);
        expect(find.text('Forward VPN'), findsOneWidget);
        expect(find.byKey(const ValueKey('vpn-uptime')), findsOneWidget);
        final clock = tester.widget<Text>(
          find.byKey(const ValueKey('vpn-uptime')),
        );
        expect(clock.data, matches(r'^\d{2,}:\d{2}:\d{2}$'));
        await tester.tap(route);
        await tester.pumpAndSettle();
        expect(routeOpens, 1);
        expectNoLayoutException(tester);
        expect(tester.binding.hasScheduledFrame, isFalse);

        if (layout.reduced) {
          await tester.pumpWidget(app(connected: false));
          expect(await tester.pumpAndSettle(), lessThanOrEqualTo(2));
          expect(find.byKey(const ValueKey('vpn-uptime')), findsNothing);
          expectNoLayoutException(tester);
        }
      },
    );
  }
}

void expectNoLayoutException(WidgetTester tester) {
  final error = tester.takeException();
  expect(
    error,
    isNull,
    reason: error is FlutterError
        ? error.toDiagnosticsNode().toStringDeep()
        : null,
  );
}

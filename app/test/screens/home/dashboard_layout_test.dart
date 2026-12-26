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
        Widget app({required bool connected}) => MaterialApp(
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
              ),
              needsServer: !connected,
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
                      nodeName: getLocalText.s('No server selected'),
                    ),
              traffic: !connected
                  ? null
                  : Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      children: const [Text('↓ 104.5 MB'), Text('↑ 16.3 MB')],
                    ),
            ),
          ),
        );

        final hero = find.byKey(const ValueKey('expressive-vpn-button'));
        await tester.pumpWidget(app(connected: false));
        await tester.pumpAndSettle();
        expect(hero.hitTestable(), findsOneWidget);
        await tester.tap(hero);
        expect(setupOpens, 1);
        expectNoLayoutException(tester);

        await tester.pumpWidget(app(connected: true));
        await tester.pumpAndSettle();
        final route = find.byKey(const ValueKey('active-route-card'));
        await tester.ensureVisible(route);
        await tester.pumpAndSettle();
        expect(route.hitTestable(), findsOneWidget);
        expect(find.text('Forward VPN'), findsOneWidget);
        expect(find.byKey(const ValueKey('vpn-uptime')), findsOneWidget);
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

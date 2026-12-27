// ignore_for_file: depend_on_referenced_packages
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/home/widgets/traffic_bar.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channels = [
    MethodChannel('com.leadaxe.lxbox/methods'),
    MethodChannel('lxbox/cc/status'),
    MethodChannel('lxbox/cc/groups'),
  ];
  late Directory temp;
  late PathProviderPlatform oldPaths;
  setUp(() async {
    oldPaths = PathProviderPlatform.instance;
    temp = await Directory.systemTemp.createTemp('route_line_home_');
    await Directory('${temp.path}/docs').create();
    await Directory('${temp.path}/support').create();
    PathProviderPlatform.instance = _FakePathProvider(temp.path);
    SettingsStorage.resetCacheForTesting();
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
    }
  });
  tearDown(() async {
    PathProviderPlatform.instance = oldPaths;
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    SettingsStorage.resetCacheForTesting();
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  testWidgets(
    'route remains above fold and before live traffic with real dock and safe insets',
    (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      addTearDown(() => LocaleController.I.bootstrap('en'));
      final home = HomeController();
      addTearDown(home.dispose);
      final connected = HomeState(
        tunnel: TunnelStatus.connected,
        connectedSince: DateTime.now(),
        activeInGroup: 'Tallinn',
        traffic: const TrafficSnapshot(
          uploadTotal: 32000000,
          downloadTotal: 256000000,
        ),
      );
      int routeTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.dark, amoled: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.7),
            ),
            child: child!,
          ),
          home: ExpressiveHomeTabs(
            selectedIndex: 0,
            onSelect: (_) {},
            pages: [
              VpnDashboardView(
                state: connected,
                onToggle: () {},
                headerAction: ExpressiveIconButton(
                  icon: const Icon(Icons.alt_route),
                  onPressed: () {},
                ),
                route: ActiveRouteCard(
                  nodeName: '🇪🇪 Tallinn',
                  subscriptionName: 'Forward VPN',
                  latency: 27,
                  automatic: true,
                  onSelect: () => routeTaps++,
                ),
                traffic: TrafficBar(
                  state: connected,
                  controller: home,
                  showDetails: false,
                ),
              ),
              const SizedBox.shrink(),
              const SizedBox.shrink(),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final route = find.byKey(const ValueKey('active-route-card'));
      final dock = find.byKey(const ValueKey('home-floating-dock'));
      final traffic = find.byKey(const ValueKey('traffic-bar-mode-zone'));
      final routeRect = tester.getRect(route);
      expect(
        routeRect.bottom,
        lessThanOrEqualTo(tester.getTopLeft(dock).dy),
        reason:
            'Ordinary route must fit without scrolling; secondary telemetry does not outrank it. route=$routeRect, dock=${tester.getRect(dock)}, hero=${tester.getRect(find.byKey(const ValueKey('expressive-vpn-button')))}',
      );
      expect(
        routeRect.bottom,
        lessThanOrEqualTo(tester.getTopLeft(traffic).dy),
      );
      expect(
        routeRect.bottom,
        lessThanOrEqualTo(
          tester
              .getBottomLeft(
                find.byKey(const PageStorageKey('vpn-dashboard-scroll')),
              )
              .dy,
        ),
      );
      expect(route.hitTestable(), findsOneWidget);
      await tester.tap(route);
      expect(routeTaps, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('blocking notice comes before route', (tester) async {
    const noticeKey = ValueKey('test-blocking-notice');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VpnDashboardView(
            state: HomeState(),
            onToggle: () {},
            headerAction: const SizedBox.shrink(),
            route: const ActiveRouteCard(nodeName: 'Tallinn'),
            notices: const SizedBox(key: noticeKey, height: 64),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(noticeKey)).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(const ValueKey('active-route-card'))).dy,
      ),
    );
  });

  testWidgets(
    'route selection does not change reserved action slot or primary text width',
    (tester) async {
      Widget app(bool selected) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ExpressiveRouteRow(
              name: 'Tallinn',
              selected: selected,
              latency: 27,
              borderRadius: BorderRadius.circular(12),
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.text('Tallinn'));
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Tallinn')), before);
    },
  );
  testWidgets(
    'pending route has an independent details button, unchanged confirmed selection',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: ExpressiveRouteRow(
                name: 'Tallinn',
                selected: false,
                pending: true,
                borderRadius: BorderRadius.circular(12),
                onDetails: () => taps++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.hourglass_top_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
      final details = find.byTooltip('Details');
      expect(tester.getRect(details).size.width, greaterThanOrEqualTo(48));
      expect(tester.getRect(details).size.height, greaterThanOrEqualTo(48));
      await tester.tap(details);
      expect(taps, 1);
    },
  );

  testWidgets('long unbroken route name retains system accessibility scale', (
    tester,
  ) async {
    final label = 'x' * 120;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.7)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 320,
              child: ActiveRouteCard(nodeName: label),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = find.text(label);
    expect(
      find.ancestor(of: text, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/subscription_meta.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/payloads/payload_catalog_screen.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

import '../../support/android_tonal_palette_fixture.dart';

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget app(Widget screen) => MaterialApp(
    theme: expressiveTheme(brightness: Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.7)),
      child: child!,
    ),
    home: screen,
  );

  testWidgets(
    'dashboard route shows source, active server, delay and quick actions',
    (tester) async {
      phone(tester);
      var selections = 0;
      var pings = 0;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                ExpressiveVpnButton(
                  label: 'Connect',
                  icon: Icons.power_settings_new,
                  active: false,
                  transitioning: false,
                  onPressed: () {},
                ),
                ActiveRouteCard(
                  nodeName: 'Netherlands · a server with a long display name',
                  subscriptionName: 'Forward VPN',
                  latency: 37,
                  automatic: true,
                  onSelect: () => selections++,
                  onPing: () => pings++,
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Forward VPN'), findsOneWidget);
      expect(find.text('37 ms'), findsOneWidget);
      expect(find.text('Auto-select'), findsOneWidget);
      await tester.tap(find.text('Forward VPN'));
      await tester.tap(find.byTooltip('Test latency'));
      expect(selections, 1);
      expect(pings, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('device profile shows its exact saved header and can edit it', (
    tester,
  ) async {
    phone(tester);
    var profile = const SubscriptionIdentityOverride(
      sendHwid: true,
      hwid: 'server-ID-ABC',
      userAgent: 'Happ/3.8.0/android',
    );
    await tester.pumpWidget(
      app(
        DeviceIdentityScreen(
          initialProfile: profile,
          onSave: (value) async => profile = value,
          loadHeaders: () async => {
            'x-hwid': profile.hwid,
            'User-Agent': profile.userAgent,
          },
        ),
      ),
    );
    expect(find.byKey(const ValueKey('device-current-hwid')), findsOneWidget);
    final editor = find.widgetWithText(ListTile, 'x-hwid');
    final listScroll = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(editor, 160, scrollable: listScroll);
    await tester.pump();
    await tester.tap(editor);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'server-ID-COPIED');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(profile.hwid, 'server-ID-COPIED');

    final headers = find.byKey(const ValueKey('device-request-headers'));
    await tester.scrollUntilVisible(headers, 150, scrollable: listScroll);
    await tester.pump();
    await tester.tap(find.text('Actual request headers'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('x-hwid: server-ID-COPIED'),
      140,
      scrollable: listScroll,
    );
    expect(find.textContaining('x-hwid: server-ID-COPIED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'catalog reports its source, refreshes and shows adapter templates',
    (tester) async {
      phone(tester);
      final data = File('assets/community_payloads.json').readAsBytesSync();
      var refreshes = 0;
      await tester.pumpWidget(
        app(
          PayloadCatalogScreen(
            loadCatalog: () async => PayloadCatalog.parse(data),
            refreshCatalog: () async {
              refreshes++;
              return PayloadCatalog.parse(
                data,
                source: PayloadCatalogSource.github,
                updatedAt: DateTime(2026, 12, 26),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Built-in snapshot'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('catalog-refresh')));
      await tester.pumpAndSettle();
      expect(refreshes, 1);
      expect(find.text('Updated from GitHub'), findsOneWidget);
      final adapter = find.byKey(const ValueKey('catalog-adapter-forward-vpn'));
      await tester.scrollUntilVisible(adapter, 130);
      await tester.tap(adapter);
      await tester.pumpAndSettle();
      expect(find.text('Request header templates'), findsOneWidget);
      expect(find.textContaining('Happ/3.8.0/android'), findsOneWidget);
      expect(find.text('happ://add/'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'subscription card displays progress and a working quota action',
    (tester) async {
      phone(tester);
      final entry = SubscriptionEntry(
        list: SubscriptionServers(
          id: 'demo',
          name: 'Forward VPN subscription',
          enabled: true,
          tagPrefix: '',
          detourPolicy: DetourPolicy.defaults,
          url: 'https://vpn.example/sub',
          payloadId: 'forward-vpn',
          lastNodeCount: 2,
          totalNodeCount: 12,
          meta: SubscriptionMeta(
            uploadBytes: 120,
            downloadBytes: 60,
            totalBytes: 300,
            expireTimestamp:
                DateTime.now()
                    .add(const Duration(days: 14))
                    .millisecondsSinceEpoch ~/
                1000,
          ),
        ),
      );
      final controller = SubscriptionController()..debugSetEntries([entry]);
      addTearDown(controller.dispose);
      var increased = false;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: ListView(
              children: [
                SubscriptionEntryTile(
                  entry: entry,
                  subController: controller,
                  dragIndex: 0,
                  onToggle: () {},
                  onLaunchUrl: (_) {},
                  onLongPress: (_) {},
                  onTap: (_) {},
                  payloadName: 'Forward VPN',
                  onRefresh: () {},
                  onIncreaseLimit: () => increased = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Forward VPN'), findsOneWidget);
      final traffic = tester.widget<LinearProgressIndicator>(
        find.byKey(const ValueKey('traffic-meter')),
      );
      expect(traffic.value, .6);
      expect(find.byKey(const ValueKey('expiry-meter')), findsOneWidget);
      final action = find.text('Increase limit');
      await tester.scrollUntilVisible(action, 140);
      await tester.pump();
      await tester.tap(action);
      expect(increased, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  test('Monet uses Android roles and AMOLED changes the base surface only', () {
    final palettes = androidTonalPaletteFixture(const Color(0xff224466));
    final light = expressiveTheme(
      brightness: Brightness.light,
      palettes: palettes,
    );
    final dark = expressiveTheme(
      brightness: Brightness.dark,
      palettes: palettes,
      amoled: true,
    );
    expect(light.colorScheme.primary, Color(palettes['accent1']!['40']!));
    expect(dark.colorScheme.primary, Color(palettes['accent1']!['80']!));
    expect(dark.colorScheme.surface, Colors.black);
    expect(
      dark.colorScheme.surfaceContainerLow,
      Color(palettes['neutral1']!['10']!),
    );
  });
}

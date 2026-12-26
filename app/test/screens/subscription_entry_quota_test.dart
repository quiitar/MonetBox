import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/subscription_meta.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_meters.dart';

import '../parser/engine_test_setup.dart';

/// Задача 812 — лимит трафика и срок подписки видны в строке списка Servers.
void main() {
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);

  const gb = 1024 * 1024 * 1024;

  test('quota uses one matching unit and never hides nonzero usage', () {
    expect(compactSubscriptionQuota(gb * 181 ~/ 10, 50 * gb), '18.1 / 50 GB');
    expect(compactSubscriptionQuota(0, 50 * gb), '0 / 50 GB');
    expect(compactSubscriptionQuota(1, 50 * gb), '<0.1 / 50 GB');
    expect(compactSubscriptionQuota(512, 1024), '0.5 / 1 KB');
  });

  Future<void> pumpTile(
    WidgetTester tester,
    SubscriptionMeta? meta, {
    bool reduceMotion = false,
    String name = 'sub',
  }) async {
    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 's1',
        name: name,
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: 'https://example.com/sub',
        lastNodeCount: 4,
        meta: meta,
      ),
      nodeCount: 4,
    );
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SubscriptionEntryTile(
            entry: entry,
            subController: controller,
            dragIndex: 0,
            onToggle: () {},
            onLaunchUrl: (_) {},
            onLongPress: (_) {},
            onTap: (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets('quota animates on arrival and changes, then settles', (
    tester,
  ) async {
    const key = ValueKey('traffic-meter');
    double? value() =>
        tester.widget<LinearProgressIndicator>(find.byKey(key)).value;
    await pumpTile(
      tester,
      const SubscriptionMeta(downloadBytes: 2 * gb, totalBytes: 10 * gb),
    );
    expect(value(), closeTo(0, .001));
    await tester.pumpAndSettle();
    expect(value(), closeTo(.2, .001));

    await pumpTile(
      tester,
      const SubscriptionMeta(downloadBytes: 7 * gb, totalBytes: 10 * gb),
    );
    expect(value(), closeTo(.2, .001));
    await tester.pumpAndSettle();
    expect(value(), closeTo(.7, .001));
  });

  testWidgets('long name and reduced motion are legible at 320 dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const name =
        'Forward VPN · A long subscription name in the list of sources';
    await pumpTile(
      tester,
      const SubscriptionMeta(downloadBytes: 8 * gb, totalBytes: 10 * gb),
      name: name,
      reduceMotion: true,
    );
    final meter = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey('traffic-meter')),
    );
    expect(meter.value, closeTo(.8, .001));
    final title = tester.widget<Text>(find.text(name));
    expect(title.maxLines, isNull);
    expect(title.overflow, isNot(TextOverflow.ellipsis));
    expect(find.byTooltip('More options'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a populated feed is compact and its actions stay explicit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 'demo',
        name: 'My subscription',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: 'https://example.com/sub',
        payloadId: 'forward-vpn',
        lastUpdated: DateTime.now(),
        lastNodeCount: 3,
        meta: SubscriptionMeta(
          downloadBytes: 18 * gb,
          totalBytes: 50 * gb,
          expireTimestamp:
              DateTime.now()
                  .add(const Duration(days: 65))
                  .millisecondsSinceEpoch ~/
              1000,
        ),
      ),
      nodeCount: 3,
    );
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    var refreshed = 0, toggled = 0, openedMenu = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SubscriptionEntryTile(
              entry: entry,
              subController: controller,
              onToggle: () => toggled++,
              onLaunchUrl: (_) {},
              onLongPress: (_) => openedMenu++,
              onTap: (_) {},
              payloadName: 'Forward VPN',
              onRefresh: () => refreshed++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rect = tester.getRect(
      find.byKey(const ValueKey('subscription-card-demo')),
    );
    expect(rect.height, lessThanOrEqualTo(196));
    expect(find.text('Forward VPN'), findsOneWidget);
    expect(find.byKey(const ValueKey('entry-expire')), findsOneWidget);
    expect(find.byKey(const ValueKey('expiry-meter')), findsNothing);
    final refresh = find.byTooltip('Refresh subscription');
    final menu = find.byTooltip('More options');
    expect(tester.getSize(refresh).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(menu).width, greaterThanOrEqualTo(48));
    await tester.tap(refresh);
    await tester.tap(menu);
    await tester.tap(find.byType(Switch));
    expect((refreshed, openedMenu, toggled), (1, 1, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'expiry meter denotes the 30 day reminder window, not plan life',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SubscriptionMeters(
              uploadBytes: 0,
              downloadBytes: 0,
              totalBytes: 0,
              expiry: DateTime(2026, 12, 27),
              now: DateTime(2026, 12, 12),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final meter = tester.widget<LinearProgressIndicator>(
        find.byKey(const ValueKey('expiry-meter')),
      );
      expect(meter.value, .5);
      expect(
        find.byTooltip('Expiry reminder window: last 30 days'),
        findsOneWidget,
      );
      expect(find.text('15 days left'), findsOneWidget);
    },
  );

  testWidgets('лимит и срок — второй строкой, словами экрана подписки', (
    tester,
  ) async {
    final expire = DateTime.now().add(const Duration(days: 18, hours: 1));
    await pumpTile(
      tester,
      SubscriptionMeta(
        uploadBytes: 2 * gb,
        downloadBytes: 10 * gb,
        totalBytes: 50 * gb,
        expireTimestamp: expire.millisecondsSinceEpoch ~/ 1000,
      ),
    );
    expect(find.text('12 / 50 GB'), findsOneWidget);
    expect(find.text('18 days left'), findsOneWidget);
  });

  testWidgets('только срок — без расхода; срок вышел — Expired', (
    tester,
  ) async {
    await pumpTile(tester, const SubscriptionMeta(expireTimestamp: 1000));
    expect(find.byKey(const ValueKey('entry-traffic-quota')), findsNothing);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.byKey(const ValueKey('expiry-meter')), findsNothing);
  });

  testWidgets('провайдер ничего не прислал — строки нет', (tester) async {
    await pumpTile(tester, null);
    expect(find.byKey(const ValueKey('entry-traffic-quota')), findsNothing);
    expect(find.byKey(const ValueKey('entry-expire')), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/subscription_meta.dart';
import 'package:lxbox/models/ui_msg.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_entry_tile.dart';
import 'package:lxbox/screens/subscriptions_screen/widgets/subscription_meters.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/banner_palette.dart';
import 'package:lxbox/screens/subscription_detail_screen/widgets/node_budget_cut_row.dart';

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
    UpdateStatus status = UpdateStatus.never,
    DateTime? lastUpdated,
    VoidCallback? onRefresh,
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
        lastUpdateStatus: status,
        lastUpdated: lastUpdated,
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
            onRefresh: onRefresh,
          ),
        ),
      ),
    );
  }

  testWidgets('invalid provider expiry does not crash card',(tester)async{await pumpTile(tester,const SubscriptionMeta(expireTimestamp:9999999999999)); await tester.pumpAndSettle(); expect(tester.takeException(),isNull);});

  testWidgets('quota animates on arrival and changes, then settles', (
    tester,
  ) async {
    const key = ValueKey('traffic-meter');
    final semantics = tester.ensureSemantics();
    try {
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
      expect(find.bySemanticsLabel(RegExp('7 / 10 GB')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('2 / 10 GB')), findsNothing);
      await tester.pumpAndSettle();
      expect(value(), closeTo(.7, .001));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('new subscription metadata expands smoothly at 320 dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final card = find.byKey(const ValueKey('subscription-card-s1'));
    double height() => tester.getSize(card).height;
    await pumpTile(tester, null);
    await tester.pumpAndSettle();
    final absent = height();

    final meta = SubscriptionMeta(
      downloadBytes: 2 * gb,
      totalBytes: 10 * gb,
      expireTimestamp:
          DateTime.now().add(const Duration(days: 14)).millisecondsSinceEpoch ~/
          1000,
    );
    await pumpTile(tester, meta);
    expect(height(), closeTo(absent, 1));
    await tester.pump(const Duration(milliseconds: 80));
    final moving = height();
    await tester.pumpAndSettle();
    final expanded = height();
    expect(moving, greaterThan(absent));
    expect(moving, lessThan(expanded));
    expect(expanded, greaterThan(absent));
    expect(tester.takeException(), isNull);

    await pumpTile(tester, null, reduceMotion: true);
    expect(height(), closeTo(absent, 1));
    expect(find.byKey(const ValueKey('traffic-meter')), findsNothing);
    expect(find.byKey(const ValueKey('expiry-meter')), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('refresh status retargets without announcing stale results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    try {
      final refresh = find.byKey(const ValueKey('refresh-subscription-s1'));
      final updated = DateTime.now().subtract(const Duration(hours: 2));
      var calls = 0;
      Future<void> state(UpdateStatus status, {bool reduced = false}) =>
          pumpTile(
            tester,
            const SubscriptionMeta(downloadBytes: 2 * gb, totalBytes: 10 * gb),
            status: status,
            lastUpdated: status == UpdateStatus.never ? null : updated,
            onRefresh: () => calls++,
            reduceMotion: reduced,
          );
      await state(UpdateStatus.never);
      await tester.pumpAndSettle();
      await tester.tap(refresh);
      expect(calls, 1);
      await state(UpdateStatus.inProgress);
      expect(tester.widget<ExpressiveIconButton>(refresh).onPressed, isNull);
      expect(find.bySemanticsLabel(RegExp('Refreshing…')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Never updated')), findsNothing);
      await tester.pump(const Duration(milliseconds: 60));

      await state(UpdateStatus.failed);
      expect(find.text('Failed'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Failed')), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('Refreshing…')), findsNothing);
      await tester.pump(const Duration(milliseconds: 60));

      // Restart before the failed visual finishes leaving, then settle the
      // newest real value. No duplicate calls during the pending request.
      await state(UpdateStatus.inProgress);
      await tester.pump(const Duration(milliseconds: 60));
      await state(UpdateStatus.ok);
      await tester.pumpAndSettle();
      expect(find.text('Refreshing…'), findsNothing);
      expect(find.text('Failed'), findsNothing);
      expect(find.textContaining('Updated '), findsOneWidget);
      expect(tester.getSize(refresh), const Size(48, 48));
      expect(tester.takeException(), isNull);

      await state(UpdateStatus.inProgress, reduced: true);
      expect(find.text('Refreshing…'), findsOneWidget);
      expect(find.textContaining('Updated '), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'failed update retains readable status and 48dp retry at 320 dp',
    (tester) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var retries = 0;
      await pumpTile(
        tester,
        const SubscriptionMeta(
          downloadBytes: 2 * gb,
          totalBytes: 10 * gb,
          supportUrl: 'https://example.com/help',
        ),
        status: UpdateStatus.failed,
        lastUpdated: DateTime.now().subtract(const Duration(hours: 2)),
        reduceMotion: true,
        onRefresh: () => retries++,
      );

      final retry = find.byTooltip('Try again');
      expect(retry, findsOneWidget);
      expect(tester.getSize(retry), const Size(48, 48));
      expect(
        tester.getCenter(find.text('Failed')).dy,
        lessThan(tester.getCenter(retry).dy),
      );
      await tester.tap(retry);
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a parked confirmation does not keep a feed refresh ticking', (
    tester,
  ) async {
    final refresh = find.byKey(const ValueKey('refresh-subscription-s1'));
    await pumpTile(
      tester,
      null,
      status: UpdateStatus.inProgress,
      onRefresh: () {},
    );
    await tester.pump(const Duration(milliseconds: 180));
    final ctx = tester.element(find.byType(SubscriptionEntryTile));
    final pending = showDialog<void>(
      context: ctx,
      builder: (context) => AlertDialog(
        content: const Text('Confirm redirect'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 60),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.text('Confirm redirect'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.widget<ExpressiveIconButton>(refresh).onPressed, isNull);
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 350));
    await pending;
    await pumpTile(tester, null, status: UpdateStatus.ok, onRefresh: () {});
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.widget<ExpressiveIconButton>(refresh).onPressed, isNotNull);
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

  testWidgets('stale node count remains readable in light, dark and OLED', (
    tester,
  ) async {
    final entry = SubscriptionEntry(
      list: SubscriptionServers(
        id: 'stale',
        name: 'Previous subscription',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: 'https://example.invalid/sub',
        lastNodeCount: 42,
      ),
    )..debugMarkBodyCacheMissing();
    final controller = SubscriptionController()..debugSetEntries([entry]);
    addTearDown(controller.dispose);
    final stale = find.byKey(const ValueKey('entry-node-count-stale'));
    for (final (brightness, oled, fetching) in [
      (Brightness.light, false, false),
      (Brightness.light, false, true),
      (Brightness.dark, false, false),
      (Brightness.dark, true, false),
    ]) {
      entry.status = fetching ? const SubStatusFetching() : null;
      final theme = expressiveTheme(brightness: brightness, amoled: oled);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(body: SubscriptionEntryTile(
          entry: entry,
          subController: controller,
          onToggle: () {},
          onLaunchUrl: (_) {},
          onLongPress: (_) {},
          onTap: (_) {},
        )),
      ));
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(stale);
      expect(text.data, 'Last known: 42 nodes');
      expect(find.text('Fetching...'), fetching ? findsOneWidget : findsNothing);
      expect(find.text('Last known: Fetching...'), findsNothing);
      final scheme = theme.colorScheme;
      expect(text.style!.color, scheme.onSurfaceVariant);
      final a = scheme.onSurfaceVariant.computeLuminance();
      final b = scheme.surfaceContainerLow.computeLuminance();
      final contrast = a >= b ? (a+.05)/(b+.05) : (b+.05)/(a+.05);
      expect(contrast, greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('deadline warning and exhaustion use semantic theme roles', (tester) async {
    final now = DateTime(2026, 12, 12);
    final theme = expressiveTheme(brightness: Brightness.light);
    final scheme = theme.colorScheme;
    Future<void> pump(DateTime expiry, int used) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(body: SubscriptionMeters(
          uploadBytes: 0,
          downloadBytes: used,
          totalBytes: 10,
          expiry: expiry,
          now: now,
        )),
      ));
      await tester.pumpAndSettle();
    }
    await pump(now.add(const Duration(days: 15)), 6);
    final expiryMeter = find.byKey(const ValueKey('expiry-meter'));
    final traffic = find.byKey(const ValueKey('traffic-meter'));
    final label = find.text('15 days left');
    expect(tester.widget<LinearProgressIndicator>(expiryMeter).color, scheme.tertiary);
    expect(tester.widget<Text>(label).style!.color, scheme.tertiary);
    expect(tester.widget<LinearProgressIndicator>(traffic).color, scheme.primary);
    await pump(now.subtract(const Duration(days: 1)), 10);
    expect(expiryMeter, findsNothing);
    expect(tester.widget<Text>(find.text('Expired')).style!.color, scheme.error);
    expect(tester.widget<LinearProgressIndicator>(traffic).color, scheme.error);
  });

  testWidgets('partial budget cut warns, total cut reports an error', (tester) async {
    final theme = expressiveTheme(brightness: Brightness.dark);
    final scheme = theme.colorScheme;
    for (final (kept, severity, background, foreground) in [
      (42, BannerSeverity.warning, scheme.tertiaryContainer, scheme.onTertiaryContainer),
      (0, BannerSeverity.error, scheme.errorContainer, scheme.onErrorContainer),
    ]) {
      var taps = 0;
      expect(nodeBudgetSeverity(kept), severity);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(body: NodeBudgetBanner(
          message: 'Shared node budget',
          severity: nodeBudgetSeverity(kept),
          onIncrease: () => taps++,
        )),
      ));
      await tester.pumpAndSettle();
      final banner = find.byKey(const ValueKey('node-budget-banner'));
      final material = tester.widget<Material>(banner);
      expect(material.color, background);
      expect(tester.widget<Text>(find.text('Shared node budget')).style!.color, foreground);
      expect(taps, 0);
      await tester.tap(find.text('Increase limit'));
      expect(taps, 1);
    }
  });

  testWidgets('провайдер ничего не прислал — строки нет', (tester) async {
    await pumpTile(tester, null);
    expect(find.byKey(const ValueKey('entry-traffic-quota')), findsNothing);
    expect(find.byKey(const ValueKey('entry-expire')), findsNothing);
  });
}

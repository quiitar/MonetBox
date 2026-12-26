import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/update_status_row.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/payloads/payload_catalog_screen.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/services/payloads/device_profile.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/services/subscription/subscription_identity.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Widget _app(Widget child, {bool reducedMotion = true}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.light),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.7),
      disableAnimations: reducedMotion,
    ),
    child: navigator!,
  ),
  home: child,
);

void _smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _verticalList() => find
    .descendant(
      of: find.byType(ListView),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 120, scrollable: _verticalList());
  // A built child can still be outside the viewport. Flush the new offset
  // before performing the real gesture and make missed taps a test failure.
  await tester.pumpAndSettle();
  if (target.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  testWidgets(
    'release footer shows a known version and keeps updates reachable',
    (tester) async {
      _smallPhone(tester);
      var updatesOpened = 0;
      Widget footer(String version) => _app(
        Scaffold(
          body: SettingsReleaseFooter(
            version: version,
            onUpdates: () => updatesOpened++,
          ),
        ),
      );
      final version = find.byKey(const ValueKey('settings-release-version'));
      final updates = find.byKey(const ValueKey('settings-updates'));

      await tester.pumpWidget(footer('2.27.2'));
      expect(find.text('v2.27.2'), findsOneWidget);
      expect(
        tester.getRect(updates).top,
        greaterThanOrEqualTo(tester.getRect(version).bottom),
      );
      await tester.tap(updates);
      await tester.pumpAndSettle();
      expect(updatesOpened, 1);

      await tester.pumpWidget(footer('0.0.0'));
      expect(version, findsNothing);
      expect(updates.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Settings keeps device and advanced tools on separate routes', (
    tester,
  ) async {
    _smallPhone(tester);
    final controller = HomeController();
    final subscriptions = SubscriptionController();
    final updater = AutoUpdater(subscriptions);
    final oldId = SubscriptionIdentity.hwid;
    final oldSending = SubscriptionIdentity.sendHwid;
    const testId = 'private-test-identifier';
    SubscriptionIdentity.apply(hwid: testId, sendHwid: true);
    addTearDown(
      () => SubscriptionIdentity.apply(hwid: oldId, sendHwid: oldSending),
    );
    addTearDown(controller.dispose);
    addTearDown(subscriptions.dispose);
    addTearDown(updater.dispose);
    await tester.pumpWidget(
      _app(
        ExpressiveSettingsScreen(
          controller: controller,
          subController: subscriptions,
          autoUpdater: updater,
          buildRouteScreen: (_) => null,
        ),
      ),
    );
    expect(find.byKey(const ValueKey('settings-appearance')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-adapters')), findsOneWidget);
    expect(find.text('Routing and DNS'), findsNothing);

    final device = find.byKey(const ValueKey('settings-device'));
    expect(
      find.descendant(of: device, matching: find.text('Enabled')),
      findsOneWidget,
    );
    expect(find.text(testId), findsNothing);
    await tester.tap(device);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceIdentityScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final updates = find.byKey(const ValueKey('settings-updates'));
    await _reveal(tester, updates);
    await tester.tap(updates);
    await tester.pumpAndSettle();
    expect(find.byType(UpdateStatusRow), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final advanced = find.byKey(const ValueKey('settings-advanced'));
    await _reveal(tester, advanced);
    await tester.tap(advanced);
    await tester.pumpAndSettle();
    expect(find.text('Routing and DNS'), findsOneWidget);
    expect(find.text('VPN Settings'), findsOneWidget);
    expect(find.text('Diagnostics'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'HWID copy confirms in place and keeps the transferable profile',
    (tester) async {
      _smallPhone(tester);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      addTearDown(LocaleController.I.resetForTesting);
      final longId = List.filled(6, 'ab01cd23ef45').join();
      final profile = SubscriptionIdentityOverride(
        hwid: longId,
        deviceModel: 'Test device',
        sendHwid: true,
      );
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        _app(
          DeviceIdentityScreen(
            initialProfile: profile,
            onSave: (_) async {},
            loadHeaders: () async => {'x-hwid': longId},
          ),
        ),
      );

      final copy = find.byKey(const ValueKey('device-copy'));
      final import = find.byKey(const ValueKey('device-import'));
      final hwid = tester.widget<SelectableText>(
        find.byKey(const ValueKey('device-current-hwid')),
      );
      expect(hwid.maxLines, 1);
      expect(hwid.data, longId);
      expect(tester.getRect(copy).top, tester.getRect(import).top);
      expect(tester.getSize(copy).width, tester.getSize(import).width);
      expect(tester.getSize(copy).height, tester.getSize(import).height);
      expect(hwid.style?.fontFamily, isNot('monospace'));

      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(jsonDecode(clipboard!), jsonDecode(exportDeviceProfile(profile)));
      expect(tester.getSize(copy).height, tester.getSize(import).height);
      expect(
        find.descendant(of: copy, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: copy, matching: find.byIcon(Icons.copy_outlined)),
        findsOneWidget,
      );

      final headers = find.byKey(const ValueKey('device-request-headers'));
      await _reveal(tester, headers);
      await tester.tap(headers);
      await tester.pumpAndSettle();
      final header = find.text('x-hwid: $longId');
      expect(header, findsOneWidget);
      await _reveal(tester, headers);
      await tester.tap(headers);
      await tester.pumpAndSettle();
      expect(header, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('adapter details expand inline and preserve the use action', (
    tester,
  ) async {
    _smallPhone(tester);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    addTearDown(LocaleController.I.resetForTesting);
    final data = File('assets/community_payloads.json').readAsBytesSync();
    String? id;
    await tester.pumpWidget(
      _app(
        PayloadCatalogScreen(
          loadCatalog: () async => PayloadCatalog.parse(data),
          onUse: (value) => id = value,
        ),
        reducedMotion: false,
      ),
    );
    await tester.pumpAndSettle();

    final source = find.text('Встроенный каталог');
    final refresh = find.byKey(const ValueKey('catalog-refresh'));
    expect(source, findsOneWidget);
    expect(
      tester.getRect(refresh).top,
      greaterThanOrEqualTo(tester.getRect(source).bottom),
    );
    final adapter = find.byKey(const ValueKey('catalog-adapter-forward-vpn'));
    await _reveal(tester, adapter);
    await tester.tap(adapter);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    final use = find.byKey(const ValueKey('catalog-use-forward-vpn'));
    await _reveal(tester, use);
    await tester.tap(use);
    await tester.pumpAndSettle();
    expect(id, 'forward-vpn');
    expect(tester.takeException(), isNull);
  });
}

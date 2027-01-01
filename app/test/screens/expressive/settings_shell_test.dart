import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/update_status_row.dart';
import 'package:lxbox/screens/payloads/device_identity_screen.dart';
import 'package:lxbox/screens/payloads/payload_catalog_screen.dart';
import 'package:lxbox/screens/settings_hub_screen.dart';
import 'package:lxbox/screens/routing_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/services/payloads/device_profile.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';
import 'package:lxbox/services/subscription/subscription_identity.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/accent_palette_picker.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/main.dart' show themeNotifier;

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
      // The visible installed build belongs to the update destination. Users
      // should be able to tap it, not just a small trailing label.
      expect(
        tester.getRect(updates).contains(tester.getCenter(version)),
        isTrue,
      );
      expect(tester.getSize(updates).height, greaterThanOrEqualTo(48));
      await tester.tap(version);
      await tester.pumpAndSettle();
      expect(updatesOpened, 1);

      await tester.pumpWidget(footer('0.0.0'));
      expect(version, findsNothing);
      expect(updates.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Forma settings features appearance and preserves navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = HomeController();
    final subscriptions = SubscriptionController();
    final updater = AutoUpdater(subscriptions);
    addTearDown(controller.dispose);
    addTearDown(subscriptions.dispose);
    addTearDown(updater.dispose);
    final theme = expressiveTheme(brightness: Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.copyWith(
          extensions: [
            ...theme.extensions.values,
            const ClientDesign(HomeDesign.mosaic),
          ],
        ),
        home: ExpressiveSettingsScreen(
          controller: controller,
          subController: subscriptions,
          autoUpdater: updater,
          buildRouteScreen: (_) => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final appearance = find.byKey(const ValueKey('settings-appearance'));
    final device = find.byKey(const ValueKey('settings-device'));
    final adapters = find.byKey(const ValueKey('settings-adapters'));
    expect(
      tester.getSize(appearance).width,
      greaterThan(tester.getSize(device).width * 1.8),
    );
    expect(
      tester.getRect(appearance).bottom,
      lessThan(tester.getRect(device).top),
    );
    expect(tester.getTopLeft(device).dy, tester.getTopLeft(adapters).dy);
    expect(
      tester.getRect(device).right,
      lessThan(tester.getRect(adapters).left),
    );
    expect(device.hitTestable(), findsOneWidget);
    await tester.tap(device);
    await tester.pumpAndSettle();
    expect(find.byType(DeviceIdentityScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
    expect(find.byKey(const ValueKey('settings-studio')), findsNothing);
    expect(find.text('Theme Studio'), findsNothing);
    expect(find.byKey(const ValueKey('settings-adapters')), findsOneWidget);
    expect(find.text('Routing and DNS'), findsNothing);
    expect(find.byKey(const ValueKey('settings-split-tunnel')), findsNothing);
    expect(find.byKey(const ValueKey('settings-route-mode')), findsNothing);

    final device = find.byKey(const ValueKey('settings-device'));
    expect(
      find.descendant(of: device, matching: find.text('Send HWID: On')),
      findsOneWidget,
    );
    expect(find.text(testId), findsNothing);
    expect(device.hitTestable(), findsOneWidget);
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
    final preferences = find.byKey(const ValueKey('settings-app-prefs'));
    await _reveal(tester, preferences);
    expect(preferences.hitTestable(), findsOneWidget);
    final chats = find.byKey(const ValueKey('settings-support-chats'));
    await _reveal(tester, chats);
    expect(chats.hitTestable(), findsOneWidget);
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
    'Studio is absent from the spacious Settings hub, search and Appearance',
    (tester) async {
      tester.view.physicalSize = const Size(400, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = HomeController();
      final subscriptions = SubscriptionController();
      final updater = AutoUpdater(subscriptions);
      addTearDown(controller.dispose);
      addTearDown(subscriptions.dispose);
      addTearDown(updater.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: ExpressiveSettingsScreen(
            controller: controller,
            subController: subscriptions,
            autoUpdater: updater,
            buildRouteScreen: (_) => null,
          ),
        ),
      );
      final appearance = find.byKey(const ValueKey('settings-appearance'));
      final studio = find.byKey(const ValueKey('settings-studio'));
      expect(studio, findsNothing);
      expect(find.text('Theme Studio'), findsNothing);
      expect(find.byKey(const ValueKey('settings-theme-swatch')), findsNothing);
      expect(
        find.descendant(
          of: appearance,
          matching: find.byIcon(Icons.palette_outlined),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(appearance).height, greaterThanOrEqualTo(48));
      await tester.tap(find.byKey(const ValueKey('settings-search')));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('settings-search-input'));
      await tester.enterText(input, 'Theme Studio');
      await tester.pumpAndSettle();
      expect(studio, findsNothing);
      expect(appearance, findsNothing);
      await tester.enterText(input, 'Color palette');
      await tester.pumpAndSettle();
      expect(appearance.hitTestable(), findsOneWidget);
      await tester.tap(appearance);
      await tester.pumpAndSettle();
      expect(find.byType(AppearanceTab), findsOneWidget);
      expect(find.byKey(const ValueKey('open-theme-studio')), findsNothing);
      expect(find.text('Theme Studio'), findsNothing);
      expect(find.byType(AccentPalettePicker), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller?.text, 'Color palette');
      expect(appearance.hitTestable(), findsOneWidget);
      expect(studio, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings search opens the same real route and restores the query',
    (tester) async {
      _smallPhone(tester);
      final controller = HomeController();
      final subscriptions = SubscriptionController();
      final updater = AutoUpdater(subscriptions);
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
      await tester.tap(find.byKey(const ValueKey('settings-search')));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search-input'));
      await tester.enterText(field, 'DNS');
      await tester.pumpAndSettle();
      final route = find.byKey(const ValueKey('settings-search-routing-dns'));
      expect(route.hitTestable(), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-device')), findsNothing);
      await tester.tap(route);
      await tester.pump();
      await tester.pump();
      // The real destination performs asynchronous storage loading. Prove
      // navigation without timing out waiting for a pending progress wheel.
      expect(find.byType(RoutingScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'DNS');
      expect(route.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  const settingsSearchAliases = {
    'en': [
      'Poster',
      'Section',
      'Axis',
      'Mosaic',
      'Prism',
      'Obsidian',
      'Atlas',
      'Control panel',
      'Form',
      'Backup & restore',
      'Summary for support',
    ],
    'ru': [
      'Плакат',
      'Секция',
      'Ось',
      'Мозаика',
      'Призма',
      'Обсидиан',
      'Атлас',
      'Пульт',
      'Форма',
      'Резервное копирование',
      'Сводка для поддержки',
    ],
    'zh': [
      '海报',
      '分区',
      '轴线',
      '马赛克',
      '棱镜',
      '黑曜石',
      '图册',
      '控制台',
      '造型',
      '备份与恢复',
      '支持诊断摘要',
    ],
  };
  for (final entry in settingsSearchAliases.entries) {
    testWidgets('Settings finds visible feature names in ${entry.key}', (
      tester,
    ) async {
      _smallPhone(tester);
      await tester.runAsync(() => LocaleController.I.bootstrap(entry.key));
      addTearDown(LocaleController.I.resetForTesting);
      final controller = HomeController();
      final subscriptions = SubscriptionController();
      final updater = AutoUpdater(subscriptions);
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
      await tester.tap(find.byKey(const ValueKey('settings-search')));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('settings-search-input'));
      final missing = <String>[];
      for (var index = 0; index < entry.value.length; index++) {
        final query = entry.value[index];
        await tester.enterText(field, query);
        await tester.pumpAndSettle();
        final destination = index < 9
            ? find.byKey(const ValueKey('settings-appearance'))
            : index == 9
            ? find.byKey(const ValueKey('settings-app-prefs'))
            : find.text(switch (entry.key) {
                'ru' => 'Проверка URL и скорости',
                'zh' => 'URL 检查和测速',
                _ => 'URL check and speed test',
              });
        if (destination.hitTestable().evaluate().length != 1) {
          missing.add(query);
        }
      }
      for (final label in [
        'Allow rotation',
        'Two columns on wide screens',
        'System colors',
        'Copper',
        'Ocean',
        'Forest',
        'Iris',
        'Rose',
        'Slate',
        'Default',
        'System',
        'Light',
        'Dark',
        'System default',
        'English',
        'Русский',
        '中文（简体）',
      ]) {
        final query = getLocalText.s(label);
        await tester.enterText(field, query);
        await tester.pumpAndSettle();
        final appearance = find.byKey(const ValueKey('settings-appearance'));
        if (appearance.hitTestable().evaluate().length != 1) {
          missing.add(query);
        }
      }
      expect(
        missing,
        isEmpty,
        reason: 'Existing visible controls must be searchable',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Appearance keeps the four modes readable at large type', (
    tester,
  ) async {
    _smallPhone(tester);
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    addTearDown(LocaleController.I.resetForTesting);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AppearanceTab(
            loaded: true,
            allowRotation: false,
            nodeListTwoColumns: false,
            padding: const EdgeInsets.all(12),
            onAllowRotationChanged: (_) {},
            onNodeListTwoColumnsChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('open-theme-studio')), findsNothing);
    final selectedMode = find.text('Система');
    final amoled = find.text('Чёрный AMOLED');
    for (final title in [selectedMode, amoled]) {
      final tile = find.ancestor(
        of: title,
        matching: find.byType(RadioListTile<ExpressiveAppearance>),
      );
      final control = find.descendant(
        of: tile,
        matching: find.byType(Radio<ExpressiveAppearance>),
      );
      // Consistent with Settings' other choice controls: labels read first,
      // and the selection state aligns to the right edge, even at 1.7×.
      expect(title.hitTestable(), findsOneWidget);
      expect(
        tester.getCenter(control).dx,
        greaterThan(tester.getCenter(title).dx),
      );
      expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Appearance exposes every named palette even without Monet', (
    tester,
  ) async {
    _smallPhone(tester);
    final before = (themeNotifier.dynamicColor, themeNotifier.accentPreset);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: AppearanceTab(
            loaded: true,
            allowRotation: false,
            nodeListTwoColumns: false,
            padding: const EdgeInsets.all(12),
            onAllowRotationChanged: (_) {},
            onNodeListTwoColumnsChanged: (_) {},
          ),
        ),
      ),
    );
    for (final preset in AccentPreset.values) {
      final tile = find.byKey(ValueKey('accent-palette-${preset.name}'));
      await _reveal(tester, tile);
      expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    }
    final picker = tester.widget<AccentPalettePicker>(
      find.byType(AccentPalettePicker),
    );
    expect(picker.selectedPreset, before.$2);
    expect(picker.dynamicColor, before.$1);
    expect(picker.dynamicColorAvailable, themeNotifier.dynamicColorAvailable);
    expect(
      find.byKey(const ValueKey('accent-palette-system')),
      themeNotifier.dynamicColorAvailable ? findsOneWidget : findsNothing,
    );
    expect(
      (themeNotifier.dynamicColor, themeNotifier.accentPreset),
      before,
      reason: 'Opening/scrolling Settings does not persist a palette',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pending clipboard import reads once and can be canceled without saving',
    (tester) async {
      _smallPhone(tester);
      const old = SubscriptionIdentityOverride(hwid: 'old-private-id');
      const incoming = SubscriptionIdentityOverride(
        hwid: 'different-private-id',
        sendHwid: true,
      );
      final pending = Completer<Map<String, Object>>();
      var reads = 0;
      final writes = <SubscriptionIdentityOverride>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.getData') return null;
        reads++;
        return pending.future;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        _app(
          DeviceIdentityScreen(
            initialProfile: old,
            onSave: (value) async => writes.add(value),
            loadHeaders: () async => <String, String>{},
          ),
        ),
      );

      final trigger = find.byKey(const ValueKey('device-import'));
      await tester.tap(trigger);
      await tester.pump();
      await tester.tap(trigger);
      expect(reads, 1);
      expect(writes, isEmpty);
      pending.complete({'text': exportDeviceProfile(incoming)});
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(find.textContaining(incoming.hwid), findsNothing);
      expect(writes, isEmpty);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(writes, isEmpty);
      final identifier = tester.widget<SelectableText>(
        find.byKey(const ValueKey('device-current-hwid')),
      );
      expect(identifier.data, old.hwid);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'approval imports the whole profile and confirms only after save',
    (tester) async {
      _smallPhone(tester);
      const incoming = SubscriptionIdentityOverride(
        hwid: 'new-private-id',
        deviceModel: 'Demo device',
        deviceOs: 'Android',
        verOs: '15',
        userAgent: 'Demo/1.0',
        sendHwid: true,
      );
      final save = Completer<void>();
      final writes = <SubscriptionIdentityOverride>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.getData') return null;
        return {'text': exportDeviceProfile(incoming)};
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        _app(
          DeviceIdentityScreen(
            initialProfile: const SubscriptionIdentityOverride(hwid: 'old-id'),
            onSave: (value) {
              writes.add(value);
              return save.future;
            },
            loadHeaders: () async => <String, String>{},
          ),
        ),
      );
      final trigger = find.byKey(const ValueKey('device-import'));
      final initialSize = tester.getSize(trigger);
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(writes, isEmpty);
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(of: dialog, matching: find.textContaining('Send HWID')),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: dialog, matching: find.byType(FilledButton)),
      );
      await tester.pumpAndSettle();
      expect(writes, [incoming]);
      expect(find.text('Imported'), findsNothing);
      expect(tester.getSize(trigger), initialSize);
      save.complete();
      await tester.pumpAndSettle();
      expect(find.text('Imported'), findsOneWidget);
      expect(tester.getSize(trigger), initialSize);
      final identifier = tester.widget<SelectableText>(
        find.byKey(const ValueKey('device-current-hwid')),
      );
      expect(identifier.data, incoming.hwid);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.text('Imported'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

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
      // Long translated labels reflow vertically instead of being shrunk.
      expect(tester.getRect(import).top, greaterThan(tester.getRect(copy).top));
      expect(
        find.descendant(of: copy, matching: find.byType(FittedBox)),
        findsNothing,
      );
      expect(
        find.descendant(of: import, matching: find.byType(FittedBox)),
        findsNothing,
      );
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

  testWidgets(
    'asynchronous headers grow at their real height and can reverse',
    (tester) async {
      _smallPhone(tester);
      final pending = Completer<Map<String, String>>();
      final data = {
        for (var index = 0; index < 8; index++)
          'x-header-$index': 'Example value $index',
      };
      var loads = 0;
      await tester.pumpWidget(
        _app(
          DeviceIdentityScreen(
            initialProfile: const SubscriptionIdentityOverride(hwid: 'test-id'),
            onSave: (_) async {},
            loadHeaders: () =>
                ++loads == 1 ? pending.future : Future.value(data),
          ),
          reducedMotion: false,
        ),
      );
      final headers = find.byKey(const ValueKey('device-request-headers'));
      await _reveal(tester, headers);
      await tester.tap(headers);
      // Waiting for the actual result should not keep the animation scheduler
      // busy after the panel has finished opening.
      await tester.pumpAndSettle();
      final body = find.byKey(const ValueKey('device-headers-content'));
      final loadingHeight = tester.getSize(body).height;

      pending.complete(data);
      // A settled widget test has no scheduled frame yet: the first zero-time
      // pump drains the Future microtask, the next draws the new child, and
      // the last gives the just-created resize ticker its initial timestamp.
      // No fake time elapses before we verify the old height and new content.
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('x-header-7: Example value 7'),
        findsOneWidget,
      );
      await tester.pump();
      expect(tester.getSize(body).height, closeTo(loadingHeight, .5));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump(const Duration(milliseconds: 80));
      final intermediate = tester.getSize(body).height;
      await tester.pumpAndSettle();
      final finished = tester.getSize(body).height;
      expect(intermediate, greaterThan(loadingHeight));
      expect(intermediate, lessThan(finished));
      expect(
        find.textContaining('x-header-7: Example value 7'),
        findsOneWidget,
      );

      await _reveal(tester, headers);
      await tester.tap(headers);
      await tester.pump(const Duration(milliseconds: 32));
      await tester.tap(headers.hitTestable());
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(
        find.textContaining('x-header-7: Example value 7'),
        findsOneWidget,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('copy confirmation can be refreshed without duplicate I/O', (
    tester,
  ) async {
    _smallPhone(tester);
    var writes = 0;
    final transfer = Completer<SubscriptionIdentityOverride>();
    const profile = SubscriptionIdentityOverride(hwid: 'test-id');
    var loads = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') writes++;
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
          loadHeaders: () async => {'x-hwid': profile.hwid},
          loadTransferProfile: () =>
              ++loads == 1 ? transfer.future : Future.value(profile),
        ),
        reducedMotion: false,
      ),
    );
    final copy = find.byKey(const ValueKey('device-copy'));
    final import = find.byKey(const ValueKey('device-import'));
    await tester.tap(copy);
    await tester.tap(copy);
    expect(loads, 1);
    expect(writes, 0);
    transfer.complete(profile);
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(
      find.descendant(of: copy, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    expect(tester.getSize(copy).height, tester.getSize(import).height);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(writes, 2);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(
      find.descendant(of: copy, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: copy, matching: find.byIcon(Icons.copy_outlined)),
      findsOneWidget,
    );
    expect(tester.getSize(copy).height, tester.getSize(import).height);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'catalog refresh is explicit and can restart, reduced=$reduced',
      (tester) async {
        _smallPhone(tester);
        final data = File('assets/community_payloads.json').readAsBytesSync();
        final catalog = PayloadCatalog.parse(data);
        final first = Completer<PayloadCatalog>();
        final second = Completer<PayloadCatalog>();
        var refreshes = 0;
        await tester.pumpWidget(
          _app(
            PayloadCatalogScreen(
              loadCatalog: () async => catalog,
              refreshCatalog: () =>
                  ++refreshes == 1 ? first.future : second.future,
            ),
            reducedMotion: reduced,
          ),
        );
        await tester.pumpAndSettle();
        final refresh = find.byKey(const ValueKey('catalog-refresh'));
        final idleSize = tester.getSize(refresh);
        expect(
          find.descendant(of: refresh, matching: find.byType(FittedBox)),
          findsNothing,
        );
        await tester.tap(refresh);
        await tester.pump();
        if (reduced) {
          await tester.pumpAndSettle();
          expect(tester.binding.hasScheduledFrame, isFalse);
        } else {
          await tester.pump(const Duration(milliseconds: 220));
        }
        expect(find.text('Refreshing…'), findsOneWidget);
        expect(tester.getSize(refresh), idleSize);
        expect(refreshes, 1);

        first.complete(catalog);
        // In reduced motion there is no scheduled rotor frame. Drain the
        // completion and draw the re-enabled button at the same fake instant
        // before asking it to start a second request.
        await tester.pump();
        await tester.pump();
        expect(tester.widget<TextButton>(refresh).onPressed, isNotNull);
        // Start a real second request while normal-mode rotation is returning
        // to its upright position, without advancing the settling animation.
        await tester.tap(refresh);
        await tester.pump();
        expect(refreshes, 2);
        second.complete(catalog);
        await tester.pumpAndSettle();
        expect(find.text('Update'), findsOneWidget);
        expect(find.text('Refreshing…'), findsNothing);
        expect(tester.getSize(refresh), idleSize);
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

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

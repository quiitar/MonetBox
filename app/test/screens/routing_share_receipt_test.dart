// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/custom_rule.dart';
import 'package:lxbox/models/record_codec.dart';
import 'package:lxbox/screens/routing_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../parser/engine_test_setup.dart';
import 'real_io_pump.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.root);
  final String root;
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
}

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
const _mockChannels = [
  MethodChannel('com.leadaxe.lxbox/methods'),
  MethodChannel('lxbox/cc/status'),
  MethodChannel('lxbox/cc/groups'),
  MethodChannel('com.leadaxe.lxbox/utils'),
];

Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 250 && !condition(); i++) {
    await realIoStep(tester, fakeTime: const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue, reason: 'local UI operation must complete');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);
  late Directory root;
  late PathProviderPlatform previousPaths;
  late SubscriptionController sub;
  late Map<String, dynamic> originalRule;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('rules_share_local_');
    for (final d in ['support', 'docs', 'tmp']) {
      await Directory('${root.path}/$d').create();
    }
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _LocalPaths(root.path);
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    for (final ch in _mockChannels) {
      messenger.setMockMethodCallHandler(ch, (_) async => null);
    }
    sub = SubscriptionController();
    await TemplateLoader.load();
    await SettingsStorage.getAllVars();
    await SettingsStorage.saveCustomRules([
      CustomRuleTree.flat(
        id: 'share-fixture',
        name: 'Local share fixture',
        orderNum: 1000,
        domainSuffixes: const ['example.invalid'],
      ),
    ]);
    originalRule = ruleToRecord(
      (await SettingsStorage.getCustomRules()).firstWhere(
        (r) => r.id == 'share-fixture',
      ),
    );
  });

  tearDown(() async {
    for (final ch in [_shareChannel, ..._mockChannels]) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    sub.dispose();
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    PathProviderPlatform.instance = previousPaths;
    if (root.existsSync()) await root.delete(recursive: true);
  });

  for (final (label, platformReply, expectedMessage) in [
    ('dismissed', '', null),
    (
      'unavailable',
      'dev.fluttercommunity.plus/share/unavailable',
      'The share result could not be confirmed.',
    ),
    ('selected', 'test-local-action', 'Rules handed to the selected app.'),
  ]) {
    testWidgets('Rules file sharing reports $label accurately', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final home = HomeController();
      addTearDown(home.dispose);
      Map<String, dynamic>? sent;
      String? serialized;
      var calls = 0;
      messenger.setMockMethodCallHandler(_shareChannel, (call) async {
        expect(call.method, 'share');
        calls++;
        sent = Map<String, dynamic>.from(call.arguments as Map);
        final path = (sent!['paths'] as List).single as String;
        serialized = File(path).readAsStringSync();
        return platformReply;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: RoutingScreen(
            subController: sub,
            homeController: home,
            initialTab: RoutingTab.rules,
          ),
        ),
      );
      final rulesMenu = find.byTooltip('Rules menu');
      await _waitFor(tester, () => rulesMenu.evaluate().isNotEmpty);
      await tester.tap(rulesMenu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export rules...'));
      await _waitFor(
        tester,
        () => find
            .widgetWithText(CheckboxListTile, 'Local share fixture')
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckboxListTile, 'Local share fixture'),
      );
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await _waitFor(
        tester,
        () =>
            find.text('Share').evaluate().isNotEmpty ||
            find.text('Include DNS').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      if (find.text('Include DNS').evaluate().isNotEmpty) {
        await tester.tap(find.byType(FilledButton));
        await _waitFor(tester, () => find.text('Share').evaluate().isNotEmpty);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Share'));
      await _waitFor(tester, () => calls > 0);
      await tester.pump(const Duration(milliseconds: 350));
      expect(calls, 1);
      expect(sent!['mimeTypes'], ['application/json']);
      expect((sent!['paths'] as List).single, startsWith('${root.path}/tmp/'));
      final json = jsonDecode(serialized!) as Map<String, dynamic>;
      expect(json['app'], 'lxbox');
      expect(json['kind'], 'rules');
      expect(json['format'], 2);
      expect(json['rules'], [originalRule]);
      if (expectedMessage == null) {
        expect(find.byType(SnackBar), findsNothing);
      } else {
        expect(find.text(expectedMessage), findsOneWidget);
      }
      expect(find.text('Rules exported'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      for (var i = 0; SettingsStorage.hasPendingIoForTesting && i < 200; i++) {
        await realIoStep(tester);
      }
      expect(SettingsStorage.hasPendingIoForTesting, isFalse);
    });
  }
}

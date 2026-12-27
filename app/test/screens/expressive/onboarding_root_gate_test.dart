// ignore_for_file: depend_on_referenced_packages

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/main.dart' show LxBoxApp;
import 'package:lxbox/services/app_log.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';

  @override
  Future<String?> getTemporaryPath() async => path;
}

Finder _key(String name) => find.byKey(ValueKey(name));

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
}

/// The production controllers read real temporary files, whose real I/O
/// completion is not represented by WidgetTester's fake-clock frame queue.
Future<void> _until(
  WidgetTester tester,
  bool Function() ready, {
  required String reason,
}) async {
  for (var i = 0; i < 160 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  }
  expect(ready(), isTrue, reason: reason);
}

void main() {
  test(
    'welcome eligibility is classified after recovery and before seeding',
    () {
      final lines = File(
        'lib/main.dart',
      ).readAsLinesSync().map((line) => line.split('//').first).toList();
      final start = lines.indexWhere((line) => line.startsWith('void main('));
      expect(start, greaterThanOrEqualTo(0));
      int lineOf(String needle) {
        final match = lines.indexWhere((line) => line.contains(needle), start);
        expect(match, greaterThanOrEqualTo(0), reason: needle);
        return match;
      }

      final gate = lineOf('FirstRunWelcomeStore.prepare(');
      expect(gate, greaterThan(lineOf('WorkspaceStore.I.recover()')));
      expect(gate, greaterThan(lineOf('SnapshotStore.I.recover()')));
      expect(gate, lessThan(lineOf('SubscriptionIdentity.init()')));
      expect(
        gate,
        lessThan(lineOf('SettingsStorage.bootstrapAndSyncNativePrefs()')),
      );
      expect(gate, lessThan(lineOf('SettingsStorage.seedDefaultPresets(')));
      expect(gate, lessThan(lineOf('runApp(')));
    },
  );

  testWidgets('a warm native link waits for welcome and then confirms once', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('monetbox_setup_gate_');
    final oldPaths = PathProviderPlatform.instance;
    final oldUsageOverride = UsageStatsStore.debugOverride;
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel(PlatformChannels.methods);
    const utils = MethodChannel(PlatformChannels.utils);
    const streams = [
      MethodChannel(PlatformChannels.statusEvents),
      MethodChannel(PlatformChannels.ccOpenConnect),
    ];
    const url = 'https://example.invalid/subscription';
    String? pendingLink;
    var linkTakes = 0;
    var deliveredLinks = 0;
    var fetches = 0;
    final nativeCalls = <String>[];
    final client = MockClient((_) async {
      fetches++;
      return http.Response('', 400);
    });
    addTearDown(tester.view.reset);
    addTearDown(() {
      client.close();
      PathProviderPlatform.instance = oldPaths;
      UsageStatsStore.debugOverride = oldUsageOverride;
      SettingsStorage.resetCacheForTesting();
      WorkspaceController.I.resetForTesting();
      FirstRunWelcomeStore.resetForTesting();
      SharedPreferences.setMockInitialValues({});
      LocaleController.I.resetForTesting();
      AppLog.I.resetForTesting();
      DebugRegistry.I
        ..home = null
        ..sub = null
        ..autoUpdater = null
        ..ruleSetAutoUpdater = null;
      for (final channel in [methods, utils, ...streams]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
      temp.deleteSync(recursive: true);
    });

    final root = temp.path;
    Directory('$root/docs').createSync();
    Directory('$root/support').createSync();
    final usage = UsageStatsStore(Directory('$root/usage'));
    PathProviderPlatform.instance = _LocalPaths(temp.path);
    UsageStatsStore.debugOverride = usage;
    WorkspaceController.I.resetForTesting();
    SettingsStorage.resetCacheForTesting();
    FirstRunWelcomeStore.resetForTesting();
    AppLog.I.resetForTesting();
    SharedPreferences.setMockInitialValues({
      FirstRunWelcomeStore.markerKey: FirstRunWelcomeStore.pending,
    });

    messenger.setMockMethodCallHandler(methods, (call) async {
      nativeCalls.add(call.method);
      if (call.method == 'ccTakeRulesLinkRequest') {
        linkTakes++;
        final result = pendingLink;
        if (result != null) deliveredLinks++;
        pendingLink = null;
        return result;
      }
      return switch (call.method) {
        'getConfig' => '{}',
        'getVpnStatus' => 'Stopped',
        'isIgnoringBatteryOptimizations' => true,
        'requestAddTile' => 'unsupported',
        'saveConfig' => true,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      utils,
      (call) async => switch (call.method) {
        'checkNotificationPermission' => true,
        'hasCamera' => false,
        _ => null,
      },
    );
    for (final channel in streams) {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
    }

    await tester.runAsync(() async {
      // The eligibility classifier is covered separately. Start a real
      // already-pending setup, with no background update/statistics consent
      // prompt that could obscure the actual native-link confirmation.
      await usage.write(const UsageStatsState(asked: true));
      await SettingsStorage.setVar(
        SettingsStorage.updateCheckPromptVar,
        '1',
        flush: false,
      );
      await LocaleController.I.bootstrap('en');
    });

    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    await tester.pumpWidget(const LxBoxApp(showWelcome: true));
    await _idle(tester);
    final skip = _key('onboarding-skip');
    expect(skip.hitTestable(), findsOneWidget);
    expect(_key('expressive-vpn-button').hitTestable(), findsNothing);
    expect(nativeCalls, isNot(contains('requestAddTile')));
    expect(nativeCalls, isNot(contains('startVPN')));

    // One empty cold peek may service an actual launch intent before editing.
    await _until(
      tester,
      () => linkTakes > 0,
      reason: 'cold bootstrap checks the empty native pending slot',
    );
    expect(deliveredLinks, 0);
    final takesBeforeWarm = linkTakes;
    DebugRegistry.I.sub!.httpClientForTesting = client;

    // This first-run may last longer than both the old update timers. During
    // the preview no autonomous subscription/rule-set pass must run.
    await tester.pump(const Duration(seconds: 35));
    await _idle(tester);
    expect(
      AppLog.I.entries.any(
        (entry) =>
            entry.message.contains('RuleSetAutoUpdater: appStart') ||
            entry.message.contains('AutoUpdater: trigger=appStart'),
      ),
      isFalse,
      reason: 'setup must defer old background-update schedulers',
    );

    pendingLink = 'lxbox://sub/$url';
    await messenger.handlePlatformMessage(
      PlatformChannels.uiLaunch,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('pendingLink'),
      ),
      (_) {},
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _idle(tester);
    expect(skip.hitTestable(), findsOneWidget);
    expect(linkTakes, takesBeforeWarm);
    expect(pendingLink, isNotNull);
    expect(nativeCalls, isNot(contains('requestAddTile')));
    expect(nativeCalls, isNot(contains('startVPN')));
    expect(fetches, 0);

    await tester.tap(skip);
    await _until(
      tester,
      () => find.byType(AlertDialog).hitTestable().evaluate().isNotEmpty,
      reason:
          'explicit setup exit releases the native link to its real confirmation',
    );
    await _idle(tester);
    expect(skip.hitTestable(), findsNothing);
    expect(deliveredLinks, 1);
    expect(pendingLink, isNull);
    expect(fetches, 0, reason: 'the external link still requires explicit Add');
    expect(DebugRegistry.I.sub!.entries, isEmpty);
    expect(
      nativeCalls,
      isNot(contains('requestAddTile')),
      reason: 'permission UI cannot cover the external link confirmation',
    );
    final confirmation = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.textContaining(url),
    );
    expect(
      confirmation,
      findsNothing,
      reason: 'native URL is private until reveal',
    );
    expect(find.textContaining(Uri.parse(url).origin), findsOneWidget);
    final reveal = find.byKey(const ValueKey('import-reveal-address'));
    expect(reveal.hitTestable(), findsOneWidget);
    await tester.tap(reveal);
    await _idle(tester);
    final revealed = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(SelectableText),
    );
    expect(revealed, findsOneWidget);
    expect(tester.widget<SelectableText>(revealed).data, url);
    expect(fetches, 0, reason: 'revealing an address is not import consent');
    await tester.tap(reveal);
    await _idle(tester);
    expect(revealed, findsNothing);
    final cancel = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Cancel'),
    );
    expect(cancel.hitTestable(), findsOneWidget);
    await tester.tap(cancel);
    await _idle(tester);
    await tester.binding.handlePopRoute();
    await _until(
      tester,
      () => _key('expressive-vpn-button').hitTestable().evaluate().isNotEmpty,
      reason:
          'the real dashboard is reachable after declining the pending import',
    );
    await _idle(tester);
    expect(deliveredLinks, 1);
    expect(fetches, 0);
    expect(DebugRegistry.I.sub!.entries, isEmpty);
    expect(nativeCalls, isNot(contains('startVPN')));
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(FirstRunWelcomeStore.markerKey),
      FirstRunWelcomeStore.completed,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await _idle(tester);
  });
}

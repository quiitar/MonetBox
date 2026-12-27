// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/main.dart' show LxBoxApp;
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/app_log.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/parser/engine/tlv.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/url_launcher.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../parser/engine_test_setup.dart';

const _url = 'https://sub.example.invalid/private?token=secret-example';
const _secondUrl = 'https://second.example.invalid/path?key=other-secret';
const _redirect = 'https://other.example.invalid/feed';
const _nodeA =
    'vless://11111111-2222-3333-4444-555555555555@one.example.invalid:443?type=ws&security=tls#One';
const _nodeB =
    'vless://aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee@two.example.invalid:443?type=ws&security=tls#Two';
const _nodeC =
    'vless://12345678-abcd-1234-abcd-123456789abc@three.example.invalid:443?type=ws&security=tls#Three';

String _pointer(String url) =>
    'tt://?'
    '${base64Url.encode([...encodeTlv(0x00, writeVarint(2)), ...encodeTlv(0x0e, utf8.encode(url))]).replaceAll('=', '')}';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';
  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
  @override
  Future<String?> getTemporaryPath() async => path;
}

Finder _key(String name) => find.byKey(ValueKey(name));
Finder get _done => _key('welcome-import-done');
Finder get _dialog => find.byType(AlertDialog);
Finder _dialogButton(String label) =>
    find.descendant(of: _dialog, matching: find.text(label));

bool _visible(Finder finder) => finder.hitTestable().evaluate().isNotEmpty;

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 4),
  );
  expect(tester.takeException(), isNull);
}

Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  for (var i = 0; i < 180 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  }
  expect(ready(), isTrue, reason: reason);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 350));
  expect(_visible(finder), isTrue);
  await tester.tap(finder);
  // Actual controller I/O can be in flight. Let the caller wait on its
  // observable outcome with _until, rather than advancing fake time until
  // a legitimate in-progress indicator would time out.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

class _Fixture {
  List<({String name, String text})> picked = [];
  final requests = <Uri>[];
  final nativeCalls = <String>[];
  int pickerCalls = 0;

  bool get doneEnabled =>
      _visible(_done) &&
      (_done.evaluate().single.widget as ExpressiveIconButton).onPressed !=
          null;
}

Future<_Fixture> _open(WidgetTester tester) async {
  final fixture = _Fixture();
  final temp = Directory.systemTemp.createTempSync('monetbox_file_setup_');
  final oldPaths = PathProviderPlatform.instance;
  final oldUsageOverride = UsageStatsStore.debugOverride;
  final messenger = tester.binding.defaultBinaryMessenger;
  const methods = MethodChannel(PlatformChannels.methods);
  const utils = MethodChannel(PlatformChannels.utils);
  const streams = [
    MethodChannel(PlatformChannels.statusEvents),
    MethodChannel(PlatformChannels.ccOpenConnect),
  ];
  var launchReads = 0;
  final client = MockClient((request) async {
    fixture.requests.add(request.url);
    return http.Response('', 302, headers: {'location': _redirect});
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
  Directory('${temp.path}/docs').createSync();
  Directory('${temp.path}/support').createSync();
  final usage = UsageStatsStore(Directory('${temp.path}/usage'));
  PathProviderPlatform.instance = _Paths(temp.path);
  UsageStatsStore.debugOverride = usage;
  WorkspaceController.I.resetForTesting();
  SettingsStorage.resetCacheForTesting();
  FirstRunWelcomeStore.resetForTesting();
  AppLog.I.resetForTesting();
  SharedPreferences.setMockInitialValues({
    FirstRunWelcomeStore.markerKey: FirstRunWelcomeStore.pending,
  });
  messenger.setMockMethodCallHandler(methods, (call) async {
    fixture.nativeCalls.add(call.method);
    if (call.method == 'ccTakeRulesLinkRequest') {
      launchReads++;
      return null;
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
  messenger.setMockMethodCallHandler(utils, (call) async {
    if (call.method == 'pickFileViaGetContent') {
      fixture.pickerCalls++;
      return [
        for (final file in fixture.picked)
          {'name': file.name, 'bytes': utf8.encode(file.text)},
      ];
    }
    return switch (call.method) {
      'checkNotificationPermission' => true,
      'hasCamera' => false,
      'filePickerAction' => UrlLauncher.actionGetContent,
      _ => null,
    };
  });
  for (final channel in streams) {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
  }
  await tester.runAsync(() async {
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
  await _until(tester, () => launchReads > 0, 'root is ready for source setup');
  DebugRegistry.I.sub!.httpClientForTesting = client;
  await _tap(tester, _key('onboarding-quick-subscription'));
  await _tap(tester, _key('onboarding-other-methods'));
  return fixture;
}

Future<void> _returnToWelcome(WidgetTester tester, _Fixture fixture) async {
  await _until(tester, () => fixture.doneEnabled, 'source action settled');
  await _tap(tester, _done);
  await _until(tester, () {
    if (!_visible(_key('onboarding-finish'))) return false;
    final file = _key('onboarding-file').evaluate();
    return file.isNotEmpty &&
        (file.single.widget as ExpressivePressable).onTap != null;
  }, 'owner returned to first-run and finished its durable save/summary');
  await _idle(tester);
}

void main() {
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);

  testWidgets('first-run file URL and pointer require review before fetch', (
    tester,
  ) async {
    final f = await _open(tester);
    f.picked = [(name: 'subscription.txt', text: _url)];
    await _tap(tester, _key('onboarding-file'));
    await _until(
      tester,
      () => _visible(_dialog) || f.requests.isNotEmpty,
      'file got a review instead of silent network request',
    );
    expect(f.requests, isEmpty);
    expect(find.textContaining('https://sub.example.invalid'), findsOneWidget);
    expect(find.textContaining('secret-example'), findsNothing);
    expect(tester.widget<ExpressiveIconButton>(_done).onPressed, isNull);
    await _tap(tester, _dialogButton('Cancel'));
    await _returnToWelcome(tester, f);
    expect(f.requests, isEmpty);
    expect(DebugRegistry.I.sub!.entries, isEmpty);

    f.picked = [(name: 'multiple.txt', text: '$_url\n$_secondUrl')];
    await _tap(tester, _key('onboarding-file'));
    await _until(
      tester,
      () => _visible(_dialog) || f.requests.isNotEmpty,
      'all remote destinations in a file require review',
    );
    expect(f.requests, isEmpty);
    expect(find.textContaining('https://sub.example.invalid'), findsOneWidget);
    expect(
      find.textContaining('https://second.example.invalid'),
      findsOneWidget,
    );
    expect(find.textContaining('secret-example'), findsNothing);
    expect(find.textContaining('other-secret'), findsNothing);
    await _tap(tester, _dialogButton('Cancel'));
    await _returnToWelcome(tester, f);
    expect(f.requests, isEmpty);

    f.picked = [(name: 'pointer.txt', text: _pointer(_url))];
    await _tap(tester, _key('onboarding-file'));
    await _until(
      tester,
      () => _visible(_dialog) || f.requests.isNotEmpty,
      'pointer review identifies its actual request destination',
    );
    expect(f.requests, isEmpty);
    expect(find.textContaining('https://sub.example.invalid'), findsOneWidget);
    expect(find.textContaining('secret-example'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _tap(tester, _dialogButton('Add'));
    await _until(
      tester,
      () => f.requests.isNotEmpty,
      'confirmed pointer reached the HTTP boundary',
    );
    expect(f.requests, [Uri.parse(_url)]);
    await _until(
      tester,
      () => _visible(_dialog),
      'cross-origin redirect requires separate user consent',
    );
    expect(find.textContaining('other.example.invalid'), findsWidgets);
    expect(tester.widget<ExpressiveIconButton>(_done).onPressed, isNull);
    await _tap(tester, _dialogButton('Cancel'));
    await _returnToWelcome(tester, f);
    expect(f.requests, [Uri.parse(_url)]);
    expect(find.text('Source saved, no servers loaded'), findsOneWidget);
    expect(f.nativeCalls, isNot(contains('startVPN')));
    await tester.pumpWidget(const SizedBox.shrink());
    await _idle(tester);
  });

  testWidgets('multiple local files count their actual saved folder members', (
    tester,
  ) async {
    final f = await _open(tester);
    f.picked = [
      (name: 'one.txt', text: _nodeA),
      (name: 'two.txt', text: _nodeB),
    ];
    await _tap(tester, _key('onboarding-file'));
    await _until(tester, () => _visible(_dialog), 'local folder name review');
    await tester.enterText(
      find.descendant(of: _dialog, matching: find.byType(TextField)),
      'My local servers',
    );
    await _tap(tester, _dialogButton('Save'));
    await _until(
      tester,
      () => DebugRegistry.I.sub!.entries.any(
        (entry) =>
            entry.list is FolderServers &&
            (entry.list as FolderServers).members.length == 2,
      ),
      'both real local nodes were parsed into the saved folder',
    );
    await _returnToWelcome(tester, f);
    expect(f.requests, isEmpty);
    expect(DebugRegistry.I.sub!.entries, hasLength(1));
    final folder = DebugRegistry.I.sub!.entries.single.list as FolderServers;
    expect(folder.members.where((m) => m.node != null), hasLength(2));
    expect(find.text('2 servers saved'), findsOneWidget);
    expect(find.text('Go to home'), findsOneWidget);

    // A one-node local file takes the same fallback parser but is not a
    // remote subscription. Do not insert unnecessary network consent.
    f.picked = [(name: 'three.txt', text: _nodeC)];
    await _tap(tester, _key('onboarding-file'));
    await _until(
      tester,
      () =>
          DebugRegistry.I.sub!.entries.any((entry) => entry.list is UserServer),
      'single local file imported without remote confirmation',
    );
    await _returnToWelcome(tester, f);
    expect(f.requests, isEmpty);
    expect(find.text('3 servers saved'), findsOneWidget);
    expect(f.nativeCalls, isNot(contains('startVPN')));
    await tester.pumpWidget(const SizedBox.shrink());
    await _idle(tester);
  });
}

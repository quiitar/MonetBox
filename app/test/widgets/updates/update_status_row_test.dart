import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/update_status_row.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/update_checker.dart';
import 'package:lxbox/services/version_info.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'MonetBox',
      packageName: 'com.leadaxe.lxbox',
      version: '2.28.0-rc.3',
      buildNumber: '22800032',
      buildSignature: '',
    );
    await VersionInfo.I.init();
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('monetbox_status_');
    messenger.setMockMethodCallHandler(channel, (_) async => tmp.path);
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.setForTest(InstallSource.github);
    UpdateChecker.I.latest.value = null;
    // Prime the real file-backed cache outside the fake widget-test clock.
    await UpdateChecker.I.lastCheckFor(localVersion: VersionInfo.I.version);
  });

  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.resetForTest();
    UpdateChecker.I.latest.value = null;
    messenger.setMockMethodCallHandler(channel, null);
    await tmp.delete(recursive: true);
  });

  testWidgets('only an explicit notification panel checks on opening', (
    tester,
  ) async {
    final requests = <Uri>[];
    Widget panel(bool requested) => MaterialApp(
      home: Scaffold(
        body: UpdateStatusRow(key: ValueKey(requested), checkOnOpen: requested),
      ),
    );
    await http.runWithClient(
      () async {
        await tester.pumpWidget(panel(false));
        await tester.pumpAndSettle();
        expect(requests, isEmpty);
        expect(find.text('Check now'), findsOneWidget);

        await tester.pumpWidget(panel(true));
        await tester.pumpAndSettle();
        expect(requests.single.path, '/repos/quiitar/MonetBox/releases');
        expect(find.textContaining('Check failed:'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      () => MockClient((req) async {
        requests.add(req.url);
        // A failure avoids writing a timestamp from a widget-test fake clock;
        // service tests independently cover successful and empty responses.
        return http.Response('', 503);
      }),
    );
  });
}

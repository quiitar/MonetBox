import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/screens/about_screen.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/update_status_sheet.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/update_checker.dart';
import 'package:lxbox/services/version_info.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const methods = MethodChannel(PlatformChannels.methods);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    PackageInfo.setMockInitialValues(
      appName: 'MonetBox',
      packageName: 'com.leadaxe.lxbox',
      version: '2.27.3',
      buildNumber: '22703502',
      buildSignature: '',
    );
    await VersionInfo.I.init();
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('monetbox_changelog_');
    messenger.setMockMethodCallHandler(channel, (_) async => tmp.path);
    messenger.setMockMethodCallHandler(
      methods,
      (call) async => call.method == 'getCoreVersion' ? '1.15.0' : null,
    );
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.setForTest(InstallSource.github);
    UpdateChecker.I.latest.value = null;
    await UpdateChecker.I.lastCheckFor(localVersion: VersionInfo.I.version);
  });

  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    InstallSourceResolver.resetForTest();
    UpdateChecker.I.latest.value = null;
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(methods, null);
    await tmp.delete(recursive: true);
  });

  testWidgets(
    'offline update sheet exposes and opens the bundled changelog without checking for releases',
    (tester) async {
      final requests = <Uri>[];
      // Large assets use an isolate for UTF-8 decoding. Complete the real
      // bundled asset's cached Future before the widget fake-async zone
      // requests it; awaiting that pending cached Future from runAsync after
      // navigation otherwise deadlocks while fake-async is paused.
      final loaded = await tester.runAsync(() async {
        rootBundle.evict('assets/changelog.json');
        return rootBundle.loadString('assets/changelog.json');
      });
      expect(loaded, isNotNull);
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showUpdateStatusSheet(context),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          final entry = find.byKey(const ValueKey('update-changelog-entry'));
          await tester.ensureVisible(entry);
          await tester.pumpAndSettle();
          expect(entry.hitTestable(), findsOneWidget);
          await tester.tap(entry);
          await tester.pumpAndSettle();
          expect(find.byType(ChangelogScreen), findsOneWidget);
          // A listener attached to the completed asset Future is still queued
          // in its originating real-async zone, not by pumpAndSettle. Wait for
          // that same, already-loaded real asset before pumping the document.
          final displayedAsset = await tester.runAsync(
            () => rootBundle.loadString('assets/changelog.json'),
          );
          expect(displayedAsset, loaded);
          await tester.pumpAndSettle();
          final tag = find.byKey(const ValueKey('changelog-selected-tag'));
          expect(tag, findsOneWidget);
          expect(tester.widget<Text>(tag).data, contains('v2.27.3'));
          await tester.tap(find.byKey(const ValueKey('changelog-done')));
          await tester.pumpAndSettle();
          expect(entry.hitTestable(), findsOneWidget);
          expect(requests, isEmpty);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((req) async {
          requests.add(req.url);
          return http.Response('', 503);
        }),
      );
    },
  );

  testWidgets('About offers only MonetBox GitHub releases and keeps provenance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const utils = MethodChannel(PlatformChannels.utils);
    final opened = <String>[];
    messenger.setMockMethodCallHandler(utils, (call) async {
      if (call.method == 'openUrl') {
        opened.add((call.arguments as Map)['url'] as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(utils, null));
    for (final source in InstallSource.values) {
      InstallSourceResolver.setForTest(source);
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(source),
        home: const AboutScreen(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Installed from ${source.label}'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Google Play'), findsNothing);
      expect(find.widgetWithText(ListTile, 'F-Droid'), findsNothing);
      expect(find.text('Support the project'), findsNothing);
      expect(find.text('L×Box'), findsOneWidget);
      expect(find.text('Credits'), findsOneWidget);
      final github = find.widgetWithText(ListTile, 'GitHub');
      expect(github, findsOneWidget);
      expect(
        find.text('Installed from here'),
        source == InstallSource.github ? findsOneWidget : findsNothing,
      );
      await tester.tap(github);
      await tester.pumpAndSettle();
      expect(opened.last, 'https://github.com/quiitar/MonetBox/releases');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('About exposes history even without an available update', (
    tester,
  ) async {
    final requests = <Uri>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
        await tester.pumpAndSettle();
        final entry = find.byKey(const ValueKey('about-changelog-entry'));
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        expect(entry.hitTestable(), findsOneWidget);
        expect(requests, isEmpty);
        expect(tester.takeException(), isNull);
      },
      () => MockClient((req) async {
        requests.add(req.url);
        return http.Response('', 503);
      }),
    );
  });
}

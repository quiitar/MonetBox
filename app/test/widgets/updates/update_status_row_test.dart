import 'dart:async';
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

  // The tap runs in Flutter's fake clock; storage writes use real file I/O.
  // Drive both clocks until the actual persisted channel notification arrives.
  Future<void> tapChannelAndWait(WidgetTester tester, Finder tile) async {
    final before = UpdateChecker.I.channelChanges.value;
    await tester.tap(tile);
    for (
      var i = 0;
      i < 200 && UpdateChecker.I.channelChanges.value == before;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(UpdateChecker.I.channelChanges.value, before + 1);
    await tester.pumpAndSettle();
  }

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
  testWidgets(
    'beta preference defaults to RC, changes locally and survives reopening',
    (tester) async {
      final requests = <Uri>[];
      const betaTile = ValueKey('ota-beta-updates');
      Widget panel(int key) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: UpdateStatusRow(key: ValueKey(key)),
          ),
        ),
      );
      await tester.runAsync(
        () => SettingsStorage.setLastUpdateCheck(
          DateTime.now().subtract(const Duration(hours: 1)),
        ),
      );
      await http.runWithClient(
        () async {
          await tester.pumpWidget(panel(1));
          await tester.pumpAndSettle();
          expect(
            tester.widget<SwitchListTile>(find.byKey(betaTile)).value,
            isTrue,
          );
          expect(find.text('Last check: never'), findsOneWidget);
          expect(requests, isEmpty);

          await tapChannelAndWait(tester, find.byKey(betaTile));
          expect(
            tester.widget<SwitchListTile>(find.byKey(betaTile)).value,
            isFalse,
          );
          expect(find.text('Last check: never'), findsNothing);
          expect(requests, isEmpty);

          await tester.pumpWidget(panel(2));
          await tester.pumpAndSettle();
          expect(
            tester.widget<SwitchListTile>(find.byKey(betaTile)).value,
            isFalse,
          );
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

  testWidgets('mounted update panels reflect the selected channel', (
    tester,
  ) async {
    const betaTile = ValueKey('ota-beta-updates');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                UpdateStatusRow(key: ValueKey(1)),
                UpdateStatusRow(key: ValueKey(2)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final switches = find.byKey(betaTile);
    expect(switches, findsNWidgets(2));
    expect(
      tester.widgetList<SwitchListTile>(switches).every((tile) => tile.value),
      isTrue,
    );

    await tapChannelAndWait(tester, switches.first);
    expect(
      tester.widgetList<SwitchListTile>(switches).every((tile) => !tile.value),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('beta preference is absent from Play and F-Droid installs', (
    tester,
  ) async {
    for (final source in [InstallSource.play, InstallSource.fdroid]) {
      InstallSourceResolver.setForTest(source);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: UpdateStatusRow(key: ValueKey(source))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ota-beta-updates')), findsNothing);
      expect(find.text('Check now'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('beta preference is disabled during an explicit check', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: UpdateStatusRow(checkOnOpen: true)),
        ),
      );
      await tester.pump();
      final tile = find.byKey(const ValueKey('ota-beta-updates'));
      expect(tester.widget<SwitchListTile>(tile).onChanged, isNull);
      response.complete(http.Response('', 503));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(tile).onChanged, isNotNull);
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) => response.future));
  });

  testWidgets('beta preference reflows at 320 dp and 1.7x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.7)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(child: UpdateStatusRow()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Receive beta updates'), findsOneWidget);
    expect(
      find.text(
        'Check preliminary releases instead of stable ones. Beta versions may be less reliable.',
      ),
      findsOneWidget,
    );
    expect(find.byType(Switch), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

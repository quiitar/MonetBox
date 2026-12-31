import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/backup_screen.dart';
import 'package:lxbox/screens/backup_screen/lx_transfer_card.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/url_launcher.dart';
import 'package:lxbox/vpn/platform_channels.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');
const _share = MethodChannel('dev.fluttercommunity.plus/share');
const _utils = MethodChannel(PlatformChannels.utils);
const _methods = MethodChannel(PlatformChannels.methods);
const _plainWarning =
    'Unencrypted JSON backup. Server lists may contain private subscription links, passwords and keys.';
const _unconfirmed = 'The share result could not be confirmed.';

Future<void> _until(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 400 && !condition(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(condition(), isTrue, reason: 'export completed with a usable button');
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late int exports;
  late int shares;
  late int shareBytes;
  late String shareReply;

  setUp(() async {
    exports = shares = shareBytes = 0;
    shareReply = '';
    tmp = Directory.systemTemp.createTempSync('backup_share_result_');
    SettingsStorage.resetCacheForTesting();
    UrlLauncher.resetTelevisionCacheForTesting();
    messenger.setMockMethodCallHandler(_paths, (_) async => tmp.path);
    messenger.setMockMethodCallHandler(_utils, (_) async => false);
    messenger.setMockMethodCallHandler(_methods, (call) async {
      if (call.method == 'usageEvent' && call.arguments['n'] == 2001) {
        exports++;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(_share, (call) async {
      expect(call.method, 'share');
      final files = (call.arguments['paths'] as List).cast<String>();
      expect(files, hasLength(1));
      expect(File(files.single).existsSync(), isTrue);
      shareBytes = File(files.single).lengthSync();
      shares++;
      return shareReply;
    });
    await LocaleController.I.bootstrap('en');
    await SettingsStorage.exportRaw();
  });

  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    UrlLauncher.resetTelevisionCacheForTesting();
    for (final channel in [_paths, _utils, _methods, _share]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    LocaleController.I.resetForTesting();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  for (final desktop in [false, true]) {
    for (final outcome in ['dismissed', 'unavailable', 'success']) {
      testWidgets('${desktop ? 'desktop' : 'ordinary'} backup: $outcome', (
        tester,
      ) async {
        shareReply = switch (outcome) {
          'dismissed' => '',
          'unavailable' => 'dev.fluttercommunity.plus/share/unavailable',
          _ => 'test-only-recipient',
        };
        tester.view.physicalSize = const Size(480, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MaterialApp(home: BackupScreen()));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(
          FilledButton,
          desktop ? 'Export' : 'Export...',
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Share'), findsOneWidget);
        await tester.tap(find.text('Share'));
        await tester.pumpAndSettle();
        await _until(
          tester,
          () =>
              shares == 1 &&
              tester.widget<FilledButton>(button).onPressed != null,
        );
        expect(shares, 1);
        expect(exports, outcome == 'success' ? 1 : 0);
        expect(find.textContaining('Backup exported ('), findsNothing);
        expect(
          find.text('Backup handed to the selected app ($shareBytes bytes)'),
          outcome == 'success' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(_unconfirmed),
          outcome == 'unavailable' ? findsOneWidget : findsNothing,
        );
        if (outcome != 'success') {
          expect(find.text('Not included in the file'), findsNothing);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  for (final (language, text) in const [
    ('en', _plainWarning),
    (
      'ru',
      'JSON-бэкап без шифрования. Списки серверов могут содержать приватные ссылки подписок, пароли и ключи.',
    ),
    ('zh', 'JSON 备份未加密。服务器列表可能包含私密订阅链接、密码和密钥。'),
  ]) {
    testWidgets(
      'desktop plaintext warning before action at 320dp / 1.7× ($language)',
      (tester) async {
        var exported = false;
        await tester.runAsync(() => LocaleController.I.bootstrap(language));
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.7)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: LxTransferCard(
                  busy: false,
                  onExport: () => exported = true,
                  onImport: () {},
                ),
              ),
            ),
          ),
        );
        final warning = find.text(text);
        final export = find.widgetWithText(
          FilledButton,
          getLocalText.s('Export'),
        );
        expect(warning, findsOneWidget);
        expect(
          tester.getBottomLeft(warning).dy,
          lessThan(tester.getTopLeft(export).dy),
        );
        await tester.ensureVisible(warning);
        await tester.pumpAndSettle();
        expect(exported, false);
        await tester.ensureVisible(export);
        await tester.pumpAndSettle();
        await tester.tap(export);
        expect(exported, true);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

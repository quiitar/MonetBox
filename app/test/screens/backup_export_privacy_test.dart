import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/backup_screen/export_card.dart';
import 'package:lxbox/services/backup_service.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

const _serverWarning =
    'Unencrypted JSON backup. Server lists may contain private subscription links, passwords and keys.';
const _generalWarning = 'Unencrypted JSON backup. Keep private settings safe.';

void main() {
  testWidgets(
    'backup warning follows selected categories and export remains available',
    (tester) async {
      var serverLists = true;
      var exports = 0;
      final changes = <(BackupCategory, bool)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ExportCard(
                  serverLists: serverLists,
                  routing: true,
                  appSettings: true,
                  vpnSettings: true,
                  debugConfig: false,
                  busy: false,
                  onChange: (category, enabled) {
                    changes.add((category, enabled));
                    if (category == BackupCategory.serverLists) {
                      setState(() => serverLists = enabled);
                    }
                  },
                  onExport: () => exports++,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(_serverWarning), findsOneWidget);
      expect(find.text(_generalWarning), findsNothing);
      expect(
        find.text(
          'Includes the access token. Sensitive — leave OFF unless you know why.',
        ),
        findsOneWidget,
      );
      expect(changes, isEmpty);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Server lists'));
      await tester.pumpAndSettle();
      expect(changes, [(BackupCategory.serverLists, false)]);
      expect(find.text(_serverWarning), findsNothing);
      expect(find.text(_generalWarning), findsOneWidget);
      final export = find.widgetWithText(FilledButton, 'Export...');
      await tester.ensureVisible(export);
      await tester.tap(export);
      await tester.pumpAndSettle();
      expect(exports, 1);
    },
  );

  for (final (language, warning) in const [
    ('en', _serverWarning),
    (
      'ru',
      'JSON-бэкап без шифрования. Списки серверов могут содержать приватные ссылки подписок, пароли и ключи.',
    ),
    ('zh', 'JSON 备份未加密。服务器列表可能包含私密订阅链接、密码和密钥。'),
  ]) {
    testWidgets('private backup warning fits 320dp / 1.7× ($language)', (
      tester,
    ) async {
      await tester.runAsync(() => LocaleController.I.bootstrap(language));
      addTearDown(LocaleController.I.resetForTesting);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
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
              child: ExportCard(
                serverLists: true,
                routing: true,
                appSettings: true,
                vpnSettings: true,
                debugConfig: false,
                busy: false,
                onChange: (_, _) {},
                onExport: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text(warning), findsOneWidget);
      await tester.ensureVisible(find.text(warning));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}

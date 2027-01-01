import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/models/source_dialect.dart';
import 'package:lxbox/screens/subscriptions_screen/entry_context_menu.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/subscription/auto_updater.dart';

const _url = 'https://fixture.invalid/example';
const _platformError = 'synthetic-platform-error';

class _FixtureController extends SubscriptionController {
  bool forceStale = false;

  @override
  bool get stale => forceStale || super.stale;
}

SubscriptionEntry _subscription(String url) => SubscriptionEntry(
  list: SubscriptionServers(
    id: 'fixture-source',
    name: 'Subscription',
    enabled: true,
    tagPrefix: '',
    detourPolicy: DetourPolicy.defaults,
    url: url,
  ),
);

SubscriptionEntry _manual(SourceDialect dialect, String body) =>
    SubscriptionEntry(
      list: UserServer(
        id: 'fixture-local',
        name: 'Manual',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        rawBody: body,
        dialect: dialect,
      ),
    );

Future<_FixtureController> _open(
  WidgetTester tester,
  SubscriptionEntry entry,
) async {
  final controller = _FixtureController()..debugSetEntries([entry]);
  final updater = AutoUpdater(controller);
  addTearDown(updater.dispose);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showEntryContextMenu(
              context,
              0,
              entry,
              subController: controller,
              autoUpdater: updater,
            ),
            child: const Text('Open actual sources menu'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open actual sources menu'));
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> copied;
  late Completer<void> completion;

  setUp(LocaleController.I.resetForTesting);

  Future<_FixtureController> open(
    WidgetTester tester,
    SubscriptionEntry entry,
  ) async {
    copied = [];
    completion = Completer<void>();
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method != 'Clipboard.setData') return null;
      copied.add((call.arguments as Map)['text'] as String);
      await completion.future;
      return null;
    });
    addTearDown(() {
      if (!completion.isCompleted) completion.complete();
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      LocaleController.I.resetForTesting();
    });
    return _open(tester, entry);
  }

  testWidgets('remote copy awaits platform acknowledgement before success', (
    tester,
  ) async {
    await open(tester, _subscription(_url));
    expect(copied, isEmpty);
    final copy = find.text('Copy URL');
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, [_url]);
    final premature = find.text('URL copied').evaluate().isNotEmpty;
    completion.complete();
    await tester.pumpAndSettle();
    expect(premature, isFalse);
    expect(find.text('URL copied'), findsOneWidget);
    expect(find.text('Could not copy URL'), findsNothing);
    expect(find.text(_url), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote copy rejection reports only a localized error', (
    tester,
  ) async {
    await open(tester, _subscription(_url));
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    completion.completeError(
      PlatformException(code: 'clipboard-denied', message: _platformError),
    );
    await tester.pumpAndSettle();
    expect(copied, [_url]);
    expect(find.text('URL copied'), findsNothing);
    expect(find.text('Could not copy URL'), findsOneWidget);
    expect(find.textContaining(_platformError), findsNothing);
    expect(find.text(_url), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pending copy result after opening screen is disposed is harmless',
    (tester) async {
      await open(tester, _subscription(_url));
      await tester.tap(find.text('Copy URL'));
      await tester.pumpAndSettle();
      expect(copied, [_url]);
      await tester.pumpWidget(const SizedBox());
      completion.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('manual URI entry still copies only the first nonempty line', (
    tester,
  ) async {
    const first = 'https://fixture.invalid/manual-first';
    await open(
      tester,
      _manual(
        SourceDialect.uri,
        '\n $first\nhttps://fixture.invalid/manual-other',
      ),
    );
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    completion.complete();
    await tester.pumpAndSettle();
    expect(copied, [first]);
    expect(find.text('URL copied'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a removed source cannot be copied from its stale open menu', (
    tester,
  ) async {
    final controller = await open(tester, _subscription(_url));
    controller.debugSetEntries([]);
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    expect(find.text('URL copied'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a removed source cannot show a late clipboard receipt', (
    tester,
  ) async {
    final controller = await open(tester, _subscription(_url));
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    expect(copied, [_url]);
    controller.debugSetEntries([]);
    completion.complete();
    await tester.pumpAndSettle();
    expect(find.text('URL copied'), findsNothing);
    expect(find.text('Could not copy URL'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale workspace with retained identity cannot start a copy', (
    tester,
  ) async {
    final entry = _subscription(_url);
    final controller = await open(tester, entry);
    controller.forceStale = true;
    expect(controller.entries.single, same(entry));
    await tester.tap(find.text('Copy URL'));
    await tester.pumpAndSettle();
    expect(copied, isEmpty);
    expect(find.text('URL copied'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stale workspace with retained identity ignores a late copy receipt',
    (tester) async {
      final entry = _subscription(_url);
      final controller = await open(tester, entry);
      await tester.tap(find.text('Copy URL'));
      await tester.pumpAndSettle();
      expect(copied, [_url]);
      controller.forceStale = true;
      expect(controller.entries.single, same(entry));
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.text('URL copied'), findsNothing);
      expect(find.text('Could not copy URL'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (label, entry) in [
    ('local file key', _subscription('file:synthetic-cache-key')),
    ('empty subscription', _subscription('')),
    ('whitespace-only subscription', _subscription('  ')),
    ('empty manual URI', _manual(SourceDialect.uri, '  ')),
    (
      'sing-box JSON',
      _manual(SourceDialect.singbox, '{\n  "fixture": true\n}'),
    ),
    ('Xray JSON', _manual(SourceDialect.xray, '{\n  "fixture": true\n}')),
    ('INI', _manual(SourceDialect.wgIni, '[Interface]\n# synthetic fixture')),
    ('OVPN', _manual(SourceDialect.ovpn, '# synthetic profile\nclient')),
  ]) {
    testWidgets('$label has no misleading Copy URL action', (tester) async {
      await open(tester, entry);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Copy URL'), findsNothing);
      expect(copied, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/subscription_detail_screen/detour_mode.dart';
import 'package:lxbox/screens/subscription_detail_screen/widgets/subscription_meta.dart';
import 'package:lxbox/screens/subscription_detail_screen/widgets/subscription_settings_tab.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';

import '../parser/engine_test_setup.dart';

const _first = 'https://fixture.invalid/sub?token=synthetic-secret-1';
const _second = 'https://fixture.invalid/sub?token=synthetic-secret-2';

SubscriptionEntry _entry(String url, {String id = 'sub-1'}) =>
    SubscriptionEntry(
      list: SubscriptionServers(
        id: id,
        name: 'Subscription',
        enabled: true,
        tagPrefix: '',
        detourPolicy: DetourPolicy.defaults,
        url: url,
      ),
    );

Widget _meta(SubscriptionEntry entry) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: SubscriptionMeta(entry: entry, onOpenUrl: (_) async {}),
    ),
  ),
);

Widget _settings(
  SubscriptionEntry entry, {
  required VoidCallback onCopy,
  required VoidCallback onEdit,
  TextScaler? textScaler,
}) => MaterialApp(
  builder: textScaler == null
      ? null
      : (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
  home: Scaffold(
    body: SubscriptionSettingsTab(
      entry: entry,
      hasDetour: false,
      detourMode: DetourMode.use,
      onTagPrefixChanged: (_) {},
      onSetDetourMode: (_) {},
      onRegisterDetourServersChanged: (_) {},
      onRegisterDetourInAutoChanged: (_) {},
      onShowOverrideDetourPicker: () {},
      onDetourChainModeChanged: (_) {},
      onCopyUrl: onCopy,
      onShowIntervalPicker: () {},
      onShowOnUpdateActionPicker: () {},
      onRefreshNow: () {},
      onEditSource: onEdit,
    ),
  ),
);

Finder _visibleUrl(String url) => find.byWidgetPredicate((widget) {
  return (widget is Text && widget.data == url) ||
      (widget is SelectableText && widget.data == url);
});

void main() {
  setUpAll(loadEngineSections);
  tearDownAll(unloadEngineSections);

  testWidgets(
    'Nodes header hides link, reveal/hide and explicit copy are separate',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(_meta(_entry(_first)));
      expect(_visibleUrl(_first), findsNothing);
      expect(find.text('Link hidden'), findsOneWidget);
      expect(copied, isEmpty);
      await tester.tap(find.byTooltip('Show URL'));
      await tester.pumpAndSettle();
      expect(_visibleUrl(_first), findsOneWidget);
      expect(copied, isEmpty);
      await tester.tap(find.byTooltip('Hide URL'));
      await tester.pumpAndSettle();
      expect(_visibleUrl(_first), findsNothing);
      await tester.tap(find.byTooltip('Copy URL'));
      await tester.pumpAndSettle();
      expect(copied, [_first]);
      expect(_visibleUrl(_first), findsNothing);
      expect(find.text('URL copied'), findsOneWidget);
    },
  );

  testWidgets('revealed value does not carry over to another source or URL', (
    tester,
  ) async {
    await tester.pumpWidget(_meta(_entry(_first)));
    await tester.tap(find.byTooltip('Show URL'));
    await tester.pumpAndSettle();
    expect(_visibleUrl(_first), findsOneWidget);
    await tester.pumpWidget(_meta(_entry(_second)));
    expect(_visibleUrl(_first), findsNothing);
    expect(_visibleUrl(_second), findsNothing);
    await tester.tap(find.byTooltip('Show URL'));
    await tester.pumpAndSettle();
    expect(_visibleUrl(_second), findsOneWidget);
    await tester.pumpWidget(_meta(_entry(_second, id: 'sub-2')));
    expect(_visibleUrl(_second), findsNothing);
    expect(find.text('Link hidden'), findsOneWidget);
  });

  testWidgets('leaving foreground hides a revealed link', (tester) async {
    await tester.pumpWidget(_meta(_entry(_first)));
    await tester.tap(find.byTooltip('Show URL'));
    await tester.pumpAndSettle();
    expect(_visibleUrl(_first), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(_visibleUrl(_first), findsNothing);
    expect(find.text('Link hidden'), findsOneWidget);
  });

  testWidgets(
    'Settings source tile does not reveal URL and keeps copy/edit actions',
    (tester) async {
      var copies = 0;
      var edits = 0;
      await tester.pumpWidget(
        _settings(
          _entry(_first),
          onCopy: () => copies++,
          onEdit: () => edits++,
        ),
      );
      expect(_visibleUrl(_first), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Link hidden'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byTooltip('Show URL'));
      await tester.pumpAndSettle();
      expect(_visibleUrl(_first), findsOneWidget);
      expect(copies, 0);
      expect(edits, 0);
      await tester.tap(find.byTooltip('Hide URL'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copy URL'));
      await tester.pumpAndSettle();
      expect(copies, 1);
      expect(edits, 0);
      expect(_visibleUrl(_first), findsNothing);
      await tester.tap(find.text('Link hidden'));
      await tester.pumpAndSettle();
      expect(edits, 1);
      expect(_visibleUrl(_first), findsNothing);
    },
  );

  testWidgets('a retained page hides the link when it is off-screen', (
    tester,
  ) async {
    Widget page(bool enabled) => MaterialApp(
      home: Scaffold(
        body: TickerMode(
          enabled: enabled,
          child: SubscriptionMeta(
            entry: _entry(_first),
            onOpenUrl: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(true));
    await tester.tap(find.byTooltip('Show URL'));
    await tester.pumpAndSettle();
    expect(_visibleUrl(_first), findsOneWidget);
    await tester.pumpWidget(page(false));
    expect(_visibleUrl(_first), findsNothing);
    await tester.pumpWidget(page(true));
    expect(find.text('Link hidden'), findsOneWidget);
    expect(_visibleUrl(_first), findsNothing);
  });

  testWidgets(
    'copy failure gives honest feedback while keeping the URL hidden',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard-unavailable');
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(_meta(_entry(_first)));
      await tester.tap(find.byTooltip('Copy URL'));
      await tester.pumpAndSettle();
      expect(find.text('Could not copy URL'), findsOneWidget);
      expect(find.text('URL copied'), findsNothing);
      expect(_visibleUrl(_first), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'file source settings retain the existing file name and edit action',
    (tester) async {
      var copies = 0;
      var edits = 0;
      await tester.pumpWidget(
        _settings(
          _entry('file:fixture-local-file'),
          onCopy: () => copies++,
          onEdit: () => edits++,
        ),
      );
      final file = find.text('Source: local file');
      await tester.scrollUntilVisible(
        file,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byTooltip('Show URL'), findsNothing);
      expect(find.byTooltip('Copy URL'), findsNothing);
      await tester.tap(file);
      await tester.pumpAndSettle();
      expect(edits, 1);
      expect(copies, 0);
    },
  );

  testWidgets(
    'Settings tile fits a Russian 320dp / 1.7× layout and retains both controls',
    (tester) async {
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      addTearDown(LocaleController.I.resetForTesting);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        _settings(
          _entry(_first),
          onCopy: () {},
          onEdit: () {},
          textScaler: const TextScaler.linear(1.7),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Ссылка скрыта'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byTooltip('Показать ссылку'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The long Settings list may have built the row in its offscreen cache.
      // Scroll the actual control fully into view before the tap.
      final showButton = find.byTooltip('Показать ссылку');
      await tester.ensureVisible(showButton);
      await tester.pumpAndSettle();
      expect(tester.getCenter(showButton).dy, lessThan(640));
      await tester.tap(showButton);
      await tester.pumpAndSettle();
      expect(_visibleUrl(_first), findsOneWidget);
      expect(find.byTooltip('Скрыть ссылку'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (language, hidden, show, hide) in const [
    ('en', 'Link hidden', 'Show URL', 'Hide URL'),
    ('ru', 'Ссылка скрыта', 'Показать ссылку', 'Скрыть ссылку'),
    ('zh', '链接已隐藏', '显示链接', '隐藏链接'),
  ]) {
    testWidgets(
      'masked link remains localized at 320 dp and 1.7× ($language)',
      (tester) async {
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
                child: SubscriptionMeta(
                  entry: _entry(_first),
                  onOpenUrl: (_) async {},
                ),
              ),
            ),
          ),
        );
        expect(_visibleUrl(_first), findsNothing);
        expect(find.text(hidden), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip(show));
        await tester.pumpAndSettle();
        expect(_visibleUrl(_first), findsOneWidget);
        expect(find.byTooltip(hide), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

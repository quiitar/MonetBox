import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_settings_screen/app_settings_dialogs.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/automation_tab.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Widget _app(Widget body) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.dark, amoled: true),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(2), disableAnimations: true),
    child: navigator!,
  ),
  home: Scaffold(body: body),
);
void phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

double overflowAt(WidgetTester tester, Finder content) {
  final p = tester.renderObject<RenderParagraph>(content);
  final boxes = p.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: p.text.toPlainText().length),
  );
  final actual = boxes.fold<double>(
    0,
    (prev, b) => b.bottom > prev ? b.bottom : prev,
  );
  return actual - p.size.height;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUpAll(() async {
    final font = FontLoader('Onest');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
                .readAsBytesSync(),
          ),
        ),
      );
    await icons.load();
  });
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('audit-settings-dialogs_');
    messenger.setMockMethodCallHandler(paths, (_) async => tmp.path);
    SettingsStorage.resetCacheForTesting();
    await SettingsStorage.getAutomationReceiveEnabled();
    await LocaleController.I.bootstrap('ru');
  });
  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    await LocaleController.I.bootstrap('en');
  });
  for (final size in [const Size(320, 680), const Size(320, 520)]) {
    testWidgets(
      'automation receiver warning readable at ${size.height}dp and 200% Russian',
      (tester) async {
        phone(tester, size);
        await tester.pumpWidget(
          _app(const AutomationTab(padding: EdgeInsets.all(12))),
        );
        final title = find.text(getLocalText.s('Accept automation commands'));
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.ensureVisible(title);
        await tester.pumpAndSettle();
        await tester.tap(title);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        final content = find.text(
          getLocalText.s(
            "Any app on this device will be able to control the VPN via broadcast commands while this is on. Only turn it on if you use Tasker / Macrodroid and understand the implications.",
          ),
        );
        expect(content, findsOneWidget);
        expect(
          find.ancestor(
            of: content,
            matching: find.byType(SingleChildScrollView),
          ),
          findsWidgets,
          reason: 'warning text must be scrollable',
        );
        final loss = overflowAt(tester, content);
        await tester.tap(find.text(getLocalText.s('Cancel')));
        await tester.pumpAndSettle();
        expect(
          await tester.runAsync(
            () => SettingsStorage.getAutomationReceiveEnabled(),
          ),
          false,
        );
        expect(tester.takeException(), isNull);
        expect(
          loss,
          lessThanOrEqualTo(2),
          reason: 'security disclosure cannot be clipped',
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
    testWidgets(
      'quit-and-reopen warning readable at ${size.height}dp and 200% Russian',
      (tester) async {
        phone(tester, size);
        await tester.pumpWidget(
          _app(
            Builder(
              builder: (c) => TextButton(
                onPressed: () => AppSettingsDialogs.confirmQuitApp(c),
                child: const Text('Dialog'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Dialog'));
        await tester.pumpAndSettle();
        final content = find.text(
          getLocalText.s(
            'This will fully close the app process so the new "Forward sing-box logs" value is picked up at next launch (Libbox.setup is one-shot per process). VPN service will stop. Tap the app icon to reopen.',
          ),
        );
        expect(content, findsOneWidget);
        expect(
          find.ancestor(
            of: content,
            matching: find.byType(SingleChildScrollView),
          ),
          findsWidgets,
          reason: 'warning text must be scrollable',
        );
        final loss = overflowAt(tester, content);
        await tester.tap(find.text(getLocalText.s('Cancel')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          loss,
          lessThanOrEqualTo(2),
          reason: 'VPN service stop warning cannot be clipped',
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
}

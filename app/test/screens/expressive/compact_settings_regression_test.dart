import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/screens/app_settings_screen.dart';
import 'package:lxbox/screens/changelog_screen.dart';
import 'package:lxbox/services/changelog_history.dart';
import 'package:lxbox/services/debug/transport/server.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/vpn/platform_channels.dart';

Widget _page(Widget home, {double scale = 2}) => MaterialApp(
  theme: expressiveTheme(brightness: Brightness.dark, amoled: true),
  builder: (context, navigator) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
    child: navigator!,
  ),
  home: home,
);
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
}

Future<void> _ready(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    final scroll = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .hitTestable()
        .first;
    await tester.scrollUntilVisible(
      target,
      120,
      scrollable: scroll,
      maxScrolls: 50,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const methods = MethodChannel(PlatformChannels.methods);
  const utils = MethodChannel(PlatformChannels.utils);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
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
  });
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('compact-settings-');
    messenger.setMockMethodCallHandler(paths, (_) async => tmp.path);
    messenger.setMockMethodCallHandler(
      methods,
      (c) async => switch (c.method) {
        'areNotificationsEnabled' || 'isIgnoringBatteryOptimizations' => false,
        _ => null,
      },
    );
    messenger.setMockMethodCallHandler(
      utils,
      (c) async => switch (c.method) {
        'isTelevision' => false,
        'checkBackgroundLocationPermission' ||
        'checkNearbyWifiPermission' => true,
        'networkCountry' => 'ru',
        'getCurrentWifiInfo' => <String, dynamic>{'error': 'no_wifi'},
        _ => null,
      },
    );
    SettingsStorage.resetAbandonedIoForTesting();
    SettingsStorage.resetCacheForTesting();
    await SettingsStorage.getVpnMode();
    await SettingsStorage.setDebugEnabled(true);
    await SettingsStorage.setDebugToken('test-token-not-real-credential');
    await LocaleController.I.bootstrap('ru');
  });
  tearDown(() async {
    await SettingsStorage.settleSavesForTesting();
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(utils, null);
    await LocaleController.I.bootstrap('en');
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });
  testWidgets(
    'Appearance layout gives Russian long words room at 320 dp 200%',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(_page(const AppSettingsScreen.appearance()));
      await _ready(tester);
      final title = find.text(getLocalText.s('Allow rotation'));
      await _reveal(tester, title);
      final paragraph = tester.renderObject<RenderParagraph>(title);
      final first = paragraph.text.toPlainText().split(' ').first;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: first.length),
      );
      expect(
        boxes.map((b) => b.top).toSet().length,
        1,
        reason: 'the word must not split across two lines on compact screen',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('Changelog hero uses full text width for accessibility size', (
    tester,
  ) async {
    _phone(tester);
    final history = ReleaseHistory.parse(
      File('assets/changelog.json').readAsStringSync(),
    );
    await tester.pumpWidget(
      _page(
        ChangelogScreen(
          installedVersion: '2.27.3',
          loadHistory: () async => history,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.byKey(const ValueKey('changelog-hero-title'));
    final paragraph = tester.renderObject<RenderParagraph>(title);
    expect(
      paragraph.constraints.maxWidth,
      greaterThan(240),
      reason: 'decorative version badge must not squeeze the title',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('Debug status cannot claim exposure while server is stopped', (
    tester,
  ) async {
    _phone(tester);
    expect(DebugServer.I.running, false);
    await tester.pumpWidget(
      _page(const AppSettingsScreen(initialTab: 3), scale: 1.7),
    );
    await _ready(tester);
    await _reveal(tester, find.text(getLocalText.s('Debug API')));
    expect(
      find.text(
        getLocalText.s(
          'Exposed on http://127.0.0.1:%d (adb forward only)',
          SettingsStorage.debugPortDefault,
        ),
      ),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('Debug invalid port displays localized validation', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      _page(const AppSettingsScreen(initialTab: 3), scale: 1.7),
    );
    await _ready(tester);
    final field = find.byType(TextField);
    await _reveal(tester, field);
    await tester.enterText(field, '1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final error = tester.widget<TextField>(field).decoration?.errorText;
    expect(error, isNotNull);
    expect(error, isNot(startsWith('port must be')));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

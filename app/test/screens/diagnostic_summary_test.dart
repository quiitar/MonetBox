import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/screens/diagnostics/diagnostics_screen.dart';
import 'package:lxbox/screens/diagnostics/diagnostic_summary_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/version_info.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../parser/engine_test_setup.dart';
import '../services/assistant/assistant_fixtures.dart';

class _FixtureHome extends HomeController {
  _FixtureHome(this.snapshot);
  HomeState snapshot;
  bool staleFixture = false;

  @override
  HomeState get state => snapshot;

  @override
  bool get stale => staleFixture || super.stale;
}

const _private = 'fixture-secret-never-export';
const _url = 'https://fixture.invalid/sub?token=$_private';
const _ip = '192.0.2.1';
const _profile = 'Personal profile $_private';
const _node = 'Private node $_private';
const _report = ValueKey('diagnostic-summary-text');
const _entry = ValueKey('diagnostics-support-summary');
const _copy = ValueKey('diagnostic-summary-copy');

Widget _app(HomeController home, {double scale = 1}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: DiagnosticsScreen(homeController: home),
);

Future<void> _open(
  WidgetTester tester,
  HomeController home, {
  double scale = 1,
}) async {
  await tester.pumpWidget(_app(home, scale: scale));
  expect(find.byKey(_entry), findsOneWidget);
  await tester.ensureVisible(find.byKey(_entry));
  await tester.tap(find.byKey(_entry));
  await tester.pumpAndSettle();
  expect(find.byType(DiagnosticSummaryScreen), findsOneWidget);
  if (find.byKey(_report).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.byKey(_report),
      100,
      scrollable: find
          .descendant(
            of: find.byType(DiagnosticSummaryScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  expect(find.byKey(_report), findsOneWidget);
}

String _preview(WidgetTester tester) =>
    tester.widget<SelectableText>(find.byKey(_report)).data!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadEngineSections();
    PackageInfo.setMockInitialValues(
      appName: 'MonetBox',
      packageName: 'fixture.$_private',
      version: '2.27.6-rc.2',
      buildNumber: '22706020',
      buildSignature: _private,
    );
    await VersionInfo.I.init();
  });
  tearDownAll(unloadEngineSections);
  late _FixtureHome home;
  late List<String> copied;
  late bool failCopy;
  setUp(() async {
    await setUpTempStorage();
    await LocaleController.I.bootstrap('en');
    home = _FixtureHome(
      HomeState(
        tunnel: TunnelStatus.connected,
        configChangedNeedRestart: true,
        configLoadError: true,
        lastError: const RawMsg('$_url $_ip $_private'),
        lastStartError: '$_url $_ip $_private',
        lastStartErrorAt: DateTime.utc(2026, 12, 31),
        selectedGroup: _profile,
        highlightedNode: _node,
        activeInGroup: _node,
        delayByDirection: const {
          _profile: {_node: 846},
        },
        configRaw:
            '{"outbounds":[{"type":"vless","tag":"$_node","server":"$_ip","uuid":"$_private"}]}',
      ),
    );
    copied = [];
    failCopy = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            if (failCopy) throw PlatformException(code: _private);
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    home.dispose();
    LocaleController.I.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
    'preview is an allowlist and copies exactly what is visible only on tap',
    (tester) async {
      await _open(tester, home);
      expect(copied, isEmpty);
      final text = _preview(tester);
      expect(text, contains('MonetBox'));
      expect(text, contains('2.27.6-rc.2'));
      expect(text, contains('Android'));
      expect(text, contains('Connected'));
      expect(text, contains('Config loading error'));
      expect(text, contains('Saved configuration has pending changes'));
      for (final forbidden in [_private, _url, _ip, _profile, _node, '846']) {
        expect(text, isNot(contains(forbidden)));
      }
      expect(text.length, lessThan(512));
      await tester.ensureVisible(find.byKey(_copy));
      await tester.tap(find.byKey(_copy));
      await tester.pumpAndSettle();
      expect(copied, [text]);
      expect(find.text('Copied'), findsOneWidget);
    },
  );

  testWidgets(
    'summary is a snapshot: no new raw data on a later state update',
    (tester) async {
      await _open(tester, home);
      final text = _preview(tester);
      home.snapshot = HomeState(tunnel: TunnelStatus.stopping);
      await tester.pump();
      expect(_preview(tester), text);
      await tester.tap(find.byKey(_copy));
      await tester.pumpAndSettle();
      expect(copied, [text]);
    },
  );

  testWidgets(
    'unknown status and absent observations do not make a healthy claim or ping result',
    (tester) async {
      home.snapshot = HomeState(tunnel: TunnelStatus.unknown);
      await _open(tester, home);
      final text = _preview(tester);
      expect(text, contains('Unknown'));
      expect(text, isNot(contains('Connected')));
      expect(text, isNot(contains('Config loading error')));
      expect(text, isNot(contains('Saved configuration has pending changes')));
      expect(text, isNot(contains(' ms')));
    },
  );

  testWidgets(
    'a stale workspace provides no VPN or health facts from another workspace',
    (tester) async {
      home.staleFixture = true;
      await _open(tester, home);
      final text = _preview(tester);
      expect(text, contains('VPN state in app: Unknown'));
      expect(text, isNot(contains('Connected')));
      expect(text, isNot(contains('Config loading error')));
      expect(text, isNot(contains('Saved configuration has pending changes')));
      expect(text, isNot(contains(_private)));
    },
  );

  testWidgets(
    'only observed health signals are reported without raw error details',
    (tester) async {
      home.snapshot = HomeState(
        tunnel: TunnelStatus.disconnected,
        configChangedNeedRestart: true,
        lastStartError: '$_url $_ip $_private',
        lastStartErrorAt: DateTime.utc(2026, 12, 31),
      );
      await _open(tester, home);
      final text = _preview(tester);
      expect(text, contains('Disconnected'));
      expect(text, contains('Last start reported an error'));
      expect(text, isNot(contains(_private)));
      expect(text, isNot(contains('Saved configuration has pending changes')));
    },
  );

  testWidgets('applying changes does not recommend an unnecessary restart', (
    tester,
  ) async {
    home.snapshot = HomeState(
      tunnel: TunnelStatus.connected,
      configChangedNeedRestart: true,
      autoApplying: true,
    );
    await _open(tester, home);
    final text = _preview(tester);
    expect(text, contains('Applying…'));
    expect(text, isNot(contains('Saved configuration has pending changes')));
  });

  testWidgets(
    'copy failure is truthful and does not expose exception details',
    (tester) async {
      failCopy = true;
      await _open(tester, home);
      await tester.tap(find.byKey(_copy));
      await tester.pumpAndSettle();
      expect(copied, isEmpty);
      expect(find.text('Could not copy summary'), findsOneWidget);
      expect(find.text('Copied'), findsNothing);
      expect(find.textContaining(_private), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search discovers the summary and restores query after returning',
    (tester) async {
      await tester.pumpWidget(_app(home));
      await tester.tap(find.byKey(const ValueKey('diagnostics-search')));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('diagnostics-search-input'));
      await tester.enterText(field, 'summary support');
      await tester.pumpAndSettle();
      expect(find.byKey(_entry), findsOneWidget);
      expect(find.byKey(const ValueKey('diagnostics-pathMtu')), findsNothing);
      await tester.tap(find.byKey(_entry));
      await tester.pumpAndSettle();
      expect(find.byKey(_report), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).controller?.text,
        'summary support',
      );
    },
  );

  for (final (locale, copyLabel, versionLabel, statusLabel) in [
    (
      'en',
      'Copy summary',
      'App version: 2.27.6-rc.2',
      'VPN state in app: Connected',
    ),
    (
      'ru',
      'Копировать сводку',
      'Версия приложения: 2.27.6-rc.2',
      'Состояние VPN в приложении: Подключено',
    ),
    ('zh', '复制摘要', '应用版本：2.27.6-rc.2', '应用中的 VPN 状态：已连接'),
  ]) {
    testWidgets('$locale: 320dp / 170% text, accessible copy', (tester) async {
      if (locale != 'en') {
        await tester.runAsync(() => LocaleController.I.bootstrap(locale));
      }
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await _open(tester, home, scale: 1.7);
      expect(find.byType(DiagnosticSummaryScreen), findsOneWidget);
      final summary = _preview(tester);
      expect(summary, contains(versionLabel));
      expect(summary, contains(statusLabel));
      // The list lazily builds the preview/button on compact large-text devices.
      // Scroll like a user rather than assuming cached offscreen widgets.
      await tester.scrollUntilVisible(
        find.byKey(_copy),
        100,
        scrollable: find
            .descendant(
              of: find.byType(DiagnosticSummaryScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text(copyLabel), findsOneWidget);
      expect(find.byKey(_copy).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(_copy));
      await tester.pumpAndSettle();
      expect(copied, [summary]);
      expect(tester.takeException(), isNull);
    });
  }
}

// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/screens/app_picker_screen.dart';
import 'package:lxbox/screens/speed_test_screen.dart';
import 'package:lxbox/screens/transfer_receive_screen.dart';
import 'package:lxbox/screens/stats_screen/overview_tab.dart';
import 'package:lxbox/screens/stats_screen/overview_models.dart';
import 'package:lxbox/services/app_info_cache.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/template_loader.dart';
import 'package:lxbox/services/transfer/transfer_code.dart';
import 'package:lxbox/services/transfer/transfer_receiver.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

const capture = ValueKey('round2-a11y-capture');

class _FakeReceiver implements TransferReceiver {
  @override
  final problem = ValueNotifier<TransferProblem?>(null);
  final _done = Completer<TransferSessionEnd>();
  @override
  Future<TransferSessionEnd> get done => _done.future;
  @override
  TransferCode codeFor(List<String> hosts, String name) => TransferCode(
    addresses: hosts.map((h) => TransferEndpoint(h, 54321)).toList(),
    key: List<int>.filled(32, 0),
    name: name,
  );
  @override
  Future<void> close() async {
    if (!_done.isCompleted) _done.complete(const TransferCancelled());
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('com.leadaxe.lxbox/methods');
  const utils = MethodChannel('com.leadaxe.lxbox/utils');
  late Directory storage;
  late PathProviderPlatform previousPathProvider;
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
    final iconFile = File(
      'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
    );
    if (iconFile.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(iconFile.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    storage = await Directory.systemTemp.createTemp('round2_a11y_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPathProvider(storage.path);
    messenger.setMockMethodCallHandler(methods, (call) async {
      if (call.method == 'getAppIcon') return '';
      if (call.method == 'getInstalledApps') {
        return <dynamic>[
          {
            'packageName': 'org.example.alpha',
            'appName': 'Alpha Browser',
            'isSystemApp': false,
          },
          {
            'packageName': 'org.example.beta',
            'appName': 'Beta Messenger',
            'isSystemApp': false,
          },
        ];
      }
      return null;
    });
    messenger.setMockMethodCallHandler(utils, (_) async => null);
    AppInfoCache.resetForTest();
    AppInfoCache.retryDelays = const [];
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    await TemplateLoader.load();
  });
  tearDown(() async {
    for (final ch in [methods, utils]) {
      messenger.setMockMethodCallHandler(ch, null);
    }
    AppInfoCache.resetForTest();
    SettingsStorage.resetCacheForTesting();
    LocaleController.I.resetForTesting();
    PathProviderPlatform.instance = previousPathProvider;
    if (storage.existsSync()) await storage.delete(recursive: true);
  });
  Future<void> size(WidgetTester t, Size dimensions, String lang) async {
    await t.runAsync(() => LocaleController.I.bootstrap(lang));
    t.view.physicalSize = dimensions;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(t.view.reset);
  }

  Widget host(
    Widget home,
    double scale,
    String lang, {
    bool dark = false,
    bool rtl = false,
  }) => RepaintBoundary(
    key: capture,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: expressiveTheme(
        brightness: dark ? Brightness.dark : Brightness.light,
        amoled: dark,
      ),
      locale: Locale(lang),
      supportedLocales: LocaleController.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, nav) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: nav!,
        ),
      ),
      home: home,
    ),
  );
  Future<void> frame(WidgetTester t, String name) async {
    final out = Platform.environment['MONETBOX_A11Y_ROUND2_CAPTURE'];
    if (out == null) return;
    final rb = t.renderObject<RenderRepaintBoundary>(find.byKey(capture));
    await t.runAsync(() async {
      final img = await rb.toImage(pixelRatio: 1.5);
      try {
        final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
        Directory(out).createSync(recursive: true);
        File('$out/$name.png').writeAsBytesSync(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } finally {
        img.dispose();
      }
    });
  }

  Future<void> cleanup(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> settle(WidgetTester t) async => t.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );

  for (final (name, dimensions, scale, lang, dark, rtl) in [
    ('speed-320-1x', const Size(320, 640), 1.0, 'en', false, false),
    ('speed-360-17x', const Size(360, 640), 1.7, 'ru', true, false),
    ('speed-480-1x-rtl', const Size(480, 800), 1.0, 'en', false, true),
    ('speed-landscape-2x', const Size(740, 360), 2.0, 'ru', true, false),
  ]) {
    testWidgets(name, (t) async {
      await size(t, dimensions, lang);
      await t.runAsync(() => TemplateLoader.load());
      final controller = HomeController();
      addTearDown(controller.dispose);
      await t.pumpWidget(
        host(
          SpeedTestScreen(homeController: controller),
          scale,
          lang,
          dark: dark,
          rtl: rtl,
        ),
      );
      await settle(t);
      final errors = <Object>[];
      void check() {
        final e = t.takeException();
        if (e != null) errors.add(e);
      }

      check();
      for (
        var i = 0;
        i < 20 &&
            find.byType(DropdownButtonFormField<String>).evaluate().isEmpty;
        i++
      ) {
        await t.drag(find.byType(ListView), const Offset(0, -170));
        await settle(t);
        check();
      }
      final server = find.byType(DropdownButtonFormField<String>);
      expect(server, findsOneWidget);
      await t.ensureVisible(server);
      await settle(t);
      check();
      // Real embedded server list from TemplateLoader; no network speed test.
      final dropdown = find.descendant(
        of: server,
        matching: find.byType(DropdownButton<String>),
      );
      for (
        var i = 0;
        i < 60 &&
            (t.widget<DropdownButton<String>>(dropdown).items?.isEmpty ?? true);
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      await settle(t);
      check();
      final items = t.widget<DropdownButton<String>>(dropdown).items!;
      expect(items, isNotEmpty, reason: 'The shipped template really loaded');
      debugPrint(
        'A11Y2 $name items=${items.length} names=${items.map((i) => (i.child as Text).data).join(", ")} initialErrors=$errors',
      );
      await frame(t, '$name-idle');
      // Select the longest well-formed server name in the shipped template.
      final longest = items
          .map((i) => (i.child as Text).data!)
          .reduce((a, b) => a.length > b.length ? a : b);
      await t.tap(dropdown);
      await settle(t);
      check();
      final choice = find.text(longest).hitTestable();
      if (choice.evaluate().isEmpty) {
        final menu = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last;
        for (var i = 0; i < 12 && choice.evaluate().isEmpty; i++) {
          await t.drag(menu, const Offset(0, -150));
          await settle(t);
          check();
        }
      }
      expect(
        choice,
        findsAtLeastNWidgets(1),
        reason: 'Longest actual server is reachable',
      );
      await t.tap(choice.last);
      await settle(t);
      check();
      await frame(t, '$name-long-server');
      final chosen = t.widget<DropdownButton<String>>(dropdown).value;
      expect(
        chosen,
        items.firstWhere((i) => (i.child as Text).data == longest).value,
      );
      final streams = find.byType(DropdownButtonFormField<int>);
      await t.ensureVisible(streams);
      await settle(t);
      check();
      expect(streams.hitTestable(), findsOneWidget);
      debugPrint('A11Y2 $name longest=$longest errors=$errors');
      await cleanup(t);
      expect(
        errors,
        isEmpty,
        reason: 'speed form must not overflow on a supported viewport',
      );
    });
  }

  for (final (name, dimensions, scale, lang, dark, rtl) in [
    ('transfer-320-520-2x', const Size(320, 520), 2.0, 'ru', true, false),
    ('transfer-360-640-17x', const Size(360, 640), 1.7, 'ru', false, false),
    ('transfer-740-360-2x-rtl', const Size(740, 360), 2.0, 'en', true, true),
    ('transfer-480-800-1x', const Size(480, 800), 1.0, 'en', false, false),
  ]) {
    testWidgets(name, (t) async {
      await size(t, dimensions, lang);
      final oldAddresses = TransferReceiveScreen.addresses;
      final oldOpen = TransferReceiveScreen.openReceiver;
      final oldQr = TransferReceiveScreen.encodeQr;
      TransferReceiveScreen.addresses = () async => [
        '192.0.2.10',
        '192.0.2.11',
      ];
      TransferReceiveScreen.openReceiver = () async => _FakeReceiver();
      // Synthetic 57x57 matrix, only geometry; no real session/key or scanner.
      TransferReceiveScreen.encodeQr = (_) =>
          (side: 57, dark: List.generate(57 * 57, (i) => i.isEven));
      addTearDown(() {
        TransferReceiveScreen.addresses = oldAddresses;
        TransferReceiveScreen.openReceiver = oldOpen;
        TransferReceiveScreen.encodeQr = oldQr;
      });
      await t.pumpWidget(
        host(const TransferReceiveScreen(), scale, lang, dark: dark, rtl: rtl),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final error = t.takeException();
      final qr = find.byKey(TransferReceiveScreen.qrKey);
      expect(qr, findsOneWidget);
      final qrSize = t.getSize(qr);
      if (error == null) {
        await t.ensureVisible(qr);
        await t.pump();
      }
      final qrRect = t.getRect(qr);
      final qrFullyVisible =
          qrRect.top >= 0 && qrRect.bottom <= dimensions.height - 24;
      await frame(t, name);
      final cancel = find.widgetWithText(
        OutlinedButton,
        getLocalText.s('Cancel'),
      );
      final renew = find.widgetWithText(
        FilledButton,
        getLocalText.s('New code'),
      );
      if (error == null) {
        await t.ensureVisible(cancel);
        await t.pump();
      }
      final cancelHit = cancel.hitTestable().evaluate().isNotEmpty;
      if (error == null) {
        await t.ensureVisible(renew);
        await t.pump();
      }
      final actionsHit = cancelHit && renew.hitTestable().evaluate().isNotEmpty;
      debugPrint(
        'A11Y2 $name error=$error qr=$qrSize qrModules=57 moduleDp=${qrSize.width * .88 / 57} cancel=${t.getRect(cancel)} renew=${t.getRect(renew)} actionsHit=$actionsHit',
      );
      await frame(t, '$name-actions');
      await cleanup(t);
      expect(error, isNull);
      expect(
        actionsHit,
        isTrue,
        reason: 'Both transfer actions stay on-screen.',
      );
      expect(
        qrSize.width,
        greaterThanOrEqualTo(120),
        reason: 'QR must retain display area, geometry only',
      );
      expect(
        qrFullyVisible,
        isTrue,
        reason: 'Whole QR must fit when scrolled into view',
      );
    });
  }

  testWidgets('AppPicker checkboxes have a distinguishable accessible name', (
    t,
  ) async {
    await size(t, const Size(360, 640), 'en');
    final semantics = t.ensureSemantics();
    try {
      await t.pumpWidget(
        host(const AppPickerScreen(selected: {'org.example.alpha'}), 1, 'en'),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Alpha Browser'), findsOneWidget);
      expect(find.text('Beta Messenger'), findsOneWidget);
      final labels = <String>[];
      final nodes = <String>[];
      for (final name in ['Alpha Browser', 'Beta Messenger']) {
        final tile = find.ancestor(
          of: find.text(name),
          matching: find.byType(ListTile),
        );
        final control = find.descendant(
          of: tile,
          matching: find.byType(Checkbox),
        );
        final node = t.getSemantics(control);
        final data = node.getSemanticsData();
        labels.add(data.label);
        nodes.add(
          '$name node:${node.id}, label=[${data.label}], checked=${data.flagsCollection.isChecked}, tap=${data.hasAction(ui.SemanticsAction.tap)}, parent=${node.parent?.id}',
        );
        debugPrint(
          'A11Y2 semantics tree $name: ${t.getSemantics(tile).toStringDeep()}',
        );
      }
      debugPrint('A11Y2 apps: ${nodes.join(" / ")}');
      await frame(t, 'app-picker-a11y');
      await cleanup(t);
      expect(labels[0], contains('Alpha Browser'));
      expect(labels[1], contains('Beta Messenger'));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'Stats expanded connection row preserves host and bytes at 320dp RU 2x',
    (t) async {
      await size(t, const Size(320, 640), 'ru');
      final c = Connection(
        host: 'example.com',
        destPort: '443',
        network: 'tcp',
        upload: 8 * 1024 * 1024 * 1024,
        download: 12 * 1024 * 1024 * 1024,
      );
      final g = OutboundGroup(
        name: 'proxy',
        upload: c.upload,
        download: c.download,
        connections: [c],
      );
      final w = OverviewTab(
        loading: false,
        groups: {'proxy': g},
        totalUp: c.upload,
        totalDown: c.download,
        memory: 400 * 1024 * 1024,
        totalConns: 1,
        goroutines: 0,
        connectionsIn: 0,
        connectionsOut: 0,
        byRule: const {'final': 1},
        detourChain: (_) => [],
      );
      await t.pumpWidget(
        host(
          DefaultTabController(length: 2, child: Scaffold(body: w)),
          2,
          'ru',
          dark: true,
        ),
      );
      await settle(t);
      final errors = <Object>[];
      void check() {
        final e = t.takeException();
        if (e != null) errors.add(e);
      }

      check();
      final connectionsLabel = getLocalText.s('Connections');
      final label = t.renderObject<RenderParagraph>(
        find.text(connectionsLabel),
      );
      final lineTops = label
          .getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: connectionsLabel.length),
          )
          .map((box) => box.top)
          .toSet();
      debugPrint('A11Y2 Stats summary Connections lines=${lineTops.length}');
      expect(
        lineTops.length,
        1,
        reason: 'Keep this one-word label intact at 200%',
      );
      await frame(t, 'stats-320-2x-overview');
      final groupTitle = find.text('proxy');
      if (groupTitle.evaluate().isEmpty) {
        await t.scrollUntilVisible(groupTitle, 150);
      }
      await t.ensureVisible(groupTitle);
      await settle(t);
      check();
      await t.tap(groupTitle);
      await settle(t);
      check();
      final hostText = find.text('example.com:443');
      if (hostText.evaluate().isEmpty) {
        await t.scrollUntilVisible(hostText, 100);
      }
      await t.ensureVisible(hostText);
      await settle(t);
      check();
      final hostRect = t.getRect(hostText);
      debugPrint('A11Y2 stats errors=$errors host=$hostRect');
      await frame(t, 'stats-320-2x-expanded');
      await cleanup(t);
      expect(errors, isEmpty);
      expect(
        hostRect.width,
        greaterThan(100),
        reason: 'Preserve recognizable host identity next to traffic data',
      );
    },
  );
}

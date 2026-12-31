import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/screens/routes_workspace_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

const _designs = [
  HomeDesign.editorial,
  HomeDesign.instrument,
  HomeDesign.mosaic,
];
const _captureKey = ValueKey('redesign-routes-capture');
Finder _key(String key) => find.byKey(ValueKey(key));
Finder _target(RoutesWorkspaceTarget target) => _key('routes-${target.name}');

Future<void> _pump(
  WidgetTester tester,
  HomeDesign design, {
  required List<RoutesWorkspaceTarget> opened,
  required String mode,
  Size size = const Size(420, 900),
  double scale = 1,
  Brightness brightness = Brightness.light,
  bool amoled = false,
  bool chrome = false,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final theme = expressiveTheme(brightness: brightness, amoled: amoled);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme.copyWith(
        extensions: [...theme.extensions.values, ClientDesign(design)],
      ),
      themeAnimationDuration: Duration.zero,
      builder: (context, navigator) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: Directionality(textDirection: direction, child: navigator!),
      ),
      home: RepaintBoundary(
        key: _captureKey,
        child: Scaffold(
          appBar: chrome
              ? ExpressiveTopBar(
                  title: Text(getLocalText.s('Routes')),
                  automaticallyImplyLeading: false,
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              RoutesWorkspaceContent(modeLabel: mode, onOpen: opened.add),
            ],
          ),
          bottomNavigationBar: chrome
              ? ExpressiveBottomDock(
                  index: 2,
                  includeRoutes: true,
                  showUnreadBadge: false,
                  onSelect: (_) {},
                )
              : null,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _showAndTap(
  WidgetTester tester,
  RoutesWorkspaceTarget target,
) async {
  final finder = _target(target);
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
  expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
  await tester.tap(finder);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _capture(WidgetTester tester, Directory root, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('${root.path}/$name.png').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
  tearDown(() => LocaleController.I.resetForTesting());

  for (final design in _designs) {
    testWidgets(
      '${design.name} has the approved prominent truthful configuration mode',
      (tester) async {
        addTearDown(tester.view.reset);
        await tester.runAsync(() => LocaleController.I.bootstrap('en'));
        final suppliedMode = getLocalText.s('VPN and proxy');
        await _pump(tester, design, opened: [], mode: suppliedMode);
        final mode = find.descendant(
          of: _target(RoutesWorkspaceTarget.mode),
          matching: find.text(suppliedMode),
        );
        expect(mode, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(mode);
        // The old generic BlockRow rendered this as a 14sp detail, not as the
        // visual focal point of the approved Routes configuration overview.
        expect(paragraph.text.style!.fontSize, greaterThanOrEqualTo(22));
        expect(_key('routes-summary-${design.name}'), findsOneWidget);
        expect(find.text('VPN 1'), findsNothing);
        expect(find.text('Internet'), findsNothing);
        // The configuration control is kept one independent touch target.
        expect(
          _target(RoutesWorkspaceTarget.mode).hitTestable(),
          findsOneWidget,
        );
        expect(
          tester.getSize(_target(RoutesWorkspaceTarget.mode)).height,
          greaterThanOrEqualTo(48),
        );
      },
    );
  }

  testWidgets(
    'Atlas is an editorial list; Pult panels and Forma modules reflow the actual destinations',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('en'));
      final mode = getLocalText.s('VPN only');
      for (final design in _designs) {
        await _pump(tester, design, opened: [], mode: mode);
        final directions = _target(RoutesWorkspaceTarget.directions);
        final rules = _target(RoutesWorkspaceTarget.rules);
        final presets = _target(RoutesWorkspaceTarget.presets);
        final dns = _target(RoutesWorkspaceTarget.dns);
        final dirRect = tester.getRect(directions);
        final ruleRect = tester.getRect(rules);
        if (design == HomeDesign.editorial) {
          expect(dirRect.left, ruleRect.left);
          expect(dirRect.top, lessThan(ruleRect.top));
          expect(_key('routes-atlas-index'), findsOneWidget);
        } else {
          expect(dirRect.top, closeTo(ruleRect.top, .01));
          expect(dirRect.right, lessThan(ruleRect.left));
          if (design == HomeDesign.instrument) {
            expect(_key('routes-instrument-config-panel'), findsOneWidget);
            expect(tester.getRect(presets).left, tester.getRect(dns).left);
            expect(
              tester.getRect(presets).top,
              lessThan(tester.getRect(dns).top),
            );
          } else {
            expect(tester.getRect(presets).top, tester.getRect(dns).top);
            expect(
              tester.getRect(presets).right,
              lessThan(tester.getRect(dns).left),
            );
            expect(_key('routes-forma-modules'), findsOneWidget);
          }
        }
      }
    },
  );

  testWidgets(
    'Pult panels are visibly paired at 400dp and Forma module icons align',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      for (final design in [HomeDesign.instrument, HomeDesign.mosaic]) {
        await _pump(
          tester,
          design,
          opened: [],
          mode: getLocalText.s('VPN only'),
          size: const Size(400, 840),
        );
        final directions = _target(RoutesWorkspaceTarget.directions);
        final rules = _target(RoutesWorkspaceTarget.rules);
        expect(
          tester.getRect(directions).top,
          closeTo(tester.getRect(rules).top, .01),
        );
        expect(
          tester.getRect(directions).right,
          lessThan(tester.getRect(rules).left),
        );
        if (design == HomeDesign.mosaic) {
          final preset = find.descendant(
            of: _target(RoutesWorkspaceTarget.presets),
            matching: find.byIcon(Icons.tune_rounded),
          );
          final dns = find.descendant(
            of: _target(RoutesWorkspaceTarget.dns),
            matching: find.byIcon(Icons.dns_outlined),
          );
          expect(
            tester.getCenter(preset).dy,
            closeTo(tester.getCenter(dns).dy, .01),
          );
        }
      }
    },
  );

  testWidgets(
    'compact Russian navigation preserves whole words at 170% system type',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      for (final design in _designs) {
        await _pump(
          tester,
          design,
          opened: [],
          mode: getLocalText.s('VPN only'),
          size: const Size(320, 680),
          scale: 1.7,
        );
        for (final destination in [
          RoutesWorkspaceTarget.apps,
          RoutesWorkspaceTarget.directions,
          RoutesWorkspaceTarget.rules,
          RoutesWorkspaceTarget.presets,
          RoutesWorkspaceTarget.dns,
        ]) {
          final texts = find.descendant(
            of: _target(destination),
            matching: find.byType(Text),
          );
          for (final element in texts.evaluate()) {
            final paragraph = element.renderObject! as RenderParagraph;
            expect(paragraph.textScaler.scale(16), closeTo(27.2, .01));
            for (final word in RegExp(
              r'\S+',
            ).allMatches(paragraph.text.toPlainText())) {
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: word.start, extentOffset: word.end),
              );
              expect(
                boxes.map((box) => box.top.round()).toSet(),
                hasLength(1),
                reason:
                    '${design.name}: ${word.group(0)} must not split across rows',
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'Pult configuration nodes are connected by a neutral noninteractive map link only when paired',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      final opened = <RoutesWorkspaceTarget>[];
      final connector = _key('routes-instrument-map-connector');
      final directions = _target(RoutesWorkspaceTarget.directions);
      final rules = _target(RoutesWorkspaceTarget.rules);
      for (final size in [const Size(400, 840), const Size(840, 360)]) {
        await _pump(
          tester,
          HomeDesign.instrument,
          opened: opened,
          mode: getLocalText.s('VPN only'),
          size: size,
        );
        expect(connector, findsOneWidget);
        final a = tester.getRect(directions);
        final b = tester.getRect(rules);
        final bridge = tester.getRect(connector);
        expect(bridge.left, greaterThanOrEqualTo(a.right));
        expect(bridge.right, lessThanOrEqualTo(b.left));
        expect(bridge.center.dy, closeTo(a.center.dy, 1));
        expect(connector.hitTestable(), findsNothing);
        expect(
          find.ancestor(of: connector, matching: find.byType(IgnorePointer)),
          findsWidgets,
        );
        expect(
          find.ancestor(of: connector, matching: find.byType(ExcludeSemantics)),
          findsWidgets,
        );
        final before = opened.length;
        await tester.ensureVisible(connector);
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(connector));
        expect(opened.length, before);
        await _showAndTap(tester, RoutesWorkspaceTarget.directions);
        await _showAndTap(tester, RoutesWorkspaceTarget.rules);
        expect(opened.sublist(before), [
          RoutesWorkspaceTarget.directions,
          RoutesWorkspaceTarget.rules,
        ]);
      }
      for (final size in [const Size(320, 680), const Size(840, 360)]) {
        await _pump(
          tester,
          HomeDesign.instrument,
          opened: opened,
          mode: getLocalText.s('VPN only'),
          size: size,
          scale: 1.7,
        );
        expect(connector, findsNothing);
        expect(tester.getRect(directions).left, tester.getRect(rules).left);
        expect(
          tester.getRect(directions).top,
          lessThan(tester.getRect(rules).top),
        );
      }
      for (final design in [
        HomeDesign.editorial,
        HomeDesign.mosaic,
        HomeDesign.standard,
        HomeDesign.signal,
      ]) {
        await _pump(
          tester,
          design,
          opened: opened,
          mode: getLocalText.s('VPN only'),
        );
        expect(connector, findsNothing);
      }
    },
  );

  testWidgets(
    'wide landscape groups use available width without shrinking accessibility text',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      for (final design in _designs) {
        await _pump(
          tester,
          design,
          opened: [],
          mode: getLocalText.s('VPN only'),
          size: const Size(840, 360),
          scale: 1.7,
        );
        final mode = tester.getRect(_target(RoutesWorkspaceTarget.mode));
        final direction = tester.getRect(
          _target(RoutesWorkspaceTarget.directions),
        );
        expect(
          mode.right,
          lessThan(direction.left),
          reason: '$design keeps Connection and Routing adjacent in landscape',
        );
        expect(direction.top, lessThan(mode.bottom));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'new Routes remain operable and truthful at narrow and landscape Russian large text',
    (tester) async {
      addTearDown(tester.view.reset);
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      final layouts = [
        (size: const Size(320, 680), direction: TextDirection.ltr),
        (size: const Size(840, 360), direction: TextDirection.rtl),
      ];
      for (final design in _designs) {
        for (final layout in layouts) {
          final opened = <RoutesWorkspaceTarget>[];
          final mode = getLocalText.s('Choose VPN, proxy, or both');
          await _pump(
            tester,
            design,
            opened: opened,
            mode: mode,
            size: layout.size,
            scale: 1.7,
            brightness: Brightness.dark,
            amoled: true,
            direction: layout.direction,
          );
          expect(
            find.descendant(
              of: _target(RoutesWorkspaceTarget.mode),
              matching: find.text(mode),
            ),
            findsOneWidget,
          );
          for (final target in RoutesWorkspaceTarget.values) {
            await _showAndTap(tester, target);
          }
          expect(opened, RoutesWorkspaceTarget.values);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      }
    },
  );

  testWidgets('keyboard activation uses the real Routes destination once', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.I.bootstrap('en'));
    for (final design in _designs) {
      final opened = <RoutesWorkspaceTarget>[];
      await _pump(tester, design, opened: opened, mode: 'VPN only');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened, [RoutesWorkspaceTarget.mode]);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Default and Signal keep their original Routes structure', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.I.bootstrap('en'));
    for (final design in [HomeDesign.standard, HomeDesign.signal]) {
      final opened = <RoutesWorkspaceTarget>[];
      await _pump(tester, design, opened: opened, mode: 'VPN only');
      expect(_key('routes-summary-${design.name}'), findsNothing);
      final directions = _target(RoutesWorkspaceTarget.directions);
      final rules = _target(RoutesWorkspaceTarget.rules);
      expect(tester.getRect(directions).left, tester.getRect(rules).left);
      expect(
        tester.getRect(directions).top,
        lessThan(tester.getRect(rules).top),
      );
      for (final target in RoutesWorkspaceTarget.values) {
        await _showAndTap(tester, target);
      }
      expect(opened, RoutesWorkspaceTarget.values);
    }
  });

  testWidgets('optional actual Routes render proof', (tester) async {
    final output = Platform.environment['MONETBOX_ROUTES_REDESIGN_CAPTURE'];
    if (output == null) return;
    addTearDown(tester.view.reset);
    final root = Directory(output)..createSync(recursive: true);
    await tester.runAsync(() async {
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        Future.value(
          ByteData.sublistView(
            File(
              'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
            ).readAsBytesSync(),
          ),
        ),
      );
      await icons.load();
      await LocaleController.I.bootstrap('ru');
    });
    for (final design in _designs) {
      for (final layout in [
        (
          name: 'portrait-light',
          size: const Size(400, 840),
          scale: 1.0,
          brightness: Brightness.light,
          amoled: false,
        ),
        (
          name: 'portrait-dark',
          size: const Size(400, 840),
          scale: 1.0,
          brightness: Brightness.dark,
          amoled: false,
        ),
        (
          name: 'narrow-amoled',
          size: const Size(320, 680),
          scale: 1.7,
          brightness: Brightness.dark,
          amoled: true,
        ),
        (
          name: 'landscape-normal',
          size: const Size(840, 360),
          scale: 1.0,
          brightness: Brightness.dark,
          amoled: false,
        ),
        (
          name: 'landscape-dark',
          size: const Size(840, 360),
          scale: 1.7,
          brightness: Brightness.dark,
          amoled: false,
        ),
      ]) {
        await _pump(
          tester,
          design,
          opened: [],
          mode: getLocalText.s('VPN only'),
          size: layout.size,
          scale: layout.scale,
          brightness: layout.brightness,
          amoled: layout.amoled,
          chrome: true,
        );
        await _capture(tester, root, '${design.name}-${layout.name}');
        await tester.ensureVisible(_target(RoutesWorkspaceTarget.dns));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _capture(tester, root, '${design.name}-${layout.name}-end');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
  });
}

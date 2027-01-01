import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/screens/home/widgets/expressive_home_tabs.dart';
import 'package:lxbox/ui/theme/client_design_theme.dart';
import 'package:lxbox/ui/theme/expressive_theme_extension.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/blocks.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

import '../support/android_tonal_palette_fixture.dart';

const _capture = String.fromEnvironment('MONET_FOUNDATION_CAPTURE');
const _captureKey = ValueKey('foundation-capture');
const _designs = [
  HomeDesign.editorial,
  HomeDesign.instrument,
  HomeDesign.mosaic,
];
const _modes = [
  (Brightness.light, false, 'light'),
  (Brightness.dark, false, 'dark'),
  (Brightness.dark, true, 'amoled'),
];

Future<void> _frame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    Directory(_capture).createSync(recursive: true);
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_capture/$name.png').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  test(
    'built-in designs retain readable dynamic and manual Material roles without activating Studio',
    () {
      const dynamicSeed = Color(0xFF087D71);
      final dynamicPalette = acceptedAndroidTonalPalettes(
        androidTonalPaletteFixture(dynamicSeed),
      );
      expect(dynamicPalette, isNotNull);
      for (final (brightness, amoled, mode) in _modes) {
        for (final base in [
          for (final preset in AccentPreset.values)
            expressiveTheme(
              brightness: brightness,
              amoled: amoled,
              seed: preset.seed,
            ),
          expressiveTheme(
            brightness: brightness,
            amoled: amoled,
            seed: dynamicSeed,
            palettes: dynamicPalette,
          ),
        ]) {
          for (final design in _designs) {
            final theme = projectClientDesign(base, design);
            final tokens = theme.extension<ExpressiveThemeExtension>()!;
            expect(tokens.requestedBackdropOpacity, 0);
            expect(tokens.requestedCardOpacity, 1);
            expect(tokens.personalization.components, isEmpty);
            expect(tokens.personalization.motion, isEmpty);
            final c = theme.colorScheme;
            expect(c, base.colorScheme);
            expect(theme.scaffoldBackgroundColor, base.scaffoldBackgroundColor);
            if (amoled) expect(c.surface, Colors.black);
            for (final (background, ink) in [
              (c.primary, c.onPrimary),
              (c.secondaryContainer, c.onSecondaryContainer),
              (theme.cardTheme.color!, c.onSurface),
              (theme.cardTheme.color!, c.onSurfaceVariant),
              (theme.inputDecorationTheme.fillColor!, c.onSurface),
              (theme.inputDecorationTheme.fillColor!, c.onSurfaceVariant),
              (theme.dialogTheme.backgroundColor!, c.onSurface),
              (theme.bottomSheetTheme.backgroundColor!, c.onSurface),
            ]) {
              expect(
                _contrast(background, ink),
                greaterThanOrEqualTo(4.5),
                reason: '$design $mode $background / $ink',
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'actual shared widgets and Material dialog remain distinct and operable in all designs',
    (tester) async {
      if (_capture.isNotEmpty) {
        final loader = FontLoader('Onest');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          loader.addFont(
            Future.value(
              ByteData.sublistView(
                File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
              ),
            ),
          );
        }
        await loader.load();
        final icons = FontLoader('MaterialIcons')
          ..addFont(
            Future.value(
              ByteData.sublistView(
                File(
                  'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
                ).readAsBytesSync(),
              ),
            ),
          );
        await icons.load();
      }
      await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
      addTearDown(LocaleController.I.resetForTesting);
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final design in _designs) {
        for (final (brightness, amoled, mode) in _modes) {
          final events = <String>[];
          final theme = projectClientDesign(
            expressiveTheme(
              brightness: brightness,
              amoled: amoled,
              seed: AccentPreset.ocean.seed,
            ),
            design,
          );
          await tester.pumpWidget(
            RepaintBoundary(
              key: _captureKey,
              child: MaterialApp(
                theme: theme,
                debugShowCheckedModeBanner: false,
                themeAnimationDuration: Duration.zero,
                builder: (context, navigator) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(disableAnimations: true),
                  child: navigator!,
                ),
                home: Builder(
                  builder: (context) => Scaffold(
                    appBar: ExpressiveTopBar(
                      title: const Text('Параметры'),
                      actions: [
                        ExpressiveIconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Refresh',
                          onPressed: () => events.add('refresh'),
                        ),
                      ],
                    ),
                    body: ListView(
                      children: [
                        const BlockTitle('Основное'),
                        Block(
                          children: [
                            BlockRow(
                              title: 'Оформление',
                              leading: const Icon(Icons.palette_outlined),
                              onTap: () => events.add('appearance'),
                            ),
                            const BlockRow(
                              title: 'Профиль устройства',
                              leading: Icon(Icons.fingerprint_rounded),
                              subtitle: 'Идентификация',
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const TextField(
                                decoration: InputDecoration(
                                  labelText: 'Имя профиля',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    'Параметры',
                                    style: theme.textTheme.titleLarge,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Готово'),
                                    content: const Text('Новый вид интерфейса'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('Закрыть'),
                                      ),
                                    ],
                                  ),
                                ),
                                child: const Text('Подробнее'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    bottomNavigationBar: ExpressiveBottomDock(
                      index: 3,
                      includeRoutes: true,
                      showUnreadBadge: false,
                      onSelect: (i) => events.add('tab-$i'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$design $mode');
          await _frame(tester, '${design.name}-$mode-shared');
          await tester.tap(find.byTooltip('Refresh'));
          await tester.tap(find.text('Оформление'));
          await tester.tap(find.byKey(const ValueKey('home-tab-0')));
          expect(events, ['refresh', 'appearance', 'tab-0']);
          await tester.tap(find.text('Подробнее'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          await _frame(tester, '${design.name}-$mode-dialog');
          await tester.tap(find.text('Закрыть'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}

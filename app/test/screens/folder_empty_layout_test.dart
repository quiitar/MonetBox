// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/subscription_controller.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/screens/folder_detail_screen.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/focus_safe_tab_bar_view.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getTemporaryPath() async => root;
}

const _rootKey = ValueKey('folder-empty-test-root');
final _capture = Platform.environment['MONETBOX_FOLDER_CAPTURE'] ?? '';
Future<void> _frame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_rootKey),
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

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 4),
  );
  expect(tester.takeException(), isNull);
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
  });
  for (final (size, scale, rtl, stockTheme) in [
    (const Size(320, 680), 1.7, false, false),
    (const Size(320, 680), 1.7, false, true),
    (const Size(320, 680), 1.7, true, false),
    (const Size(840, 360), 1.7, false, false),
    (const Size(400, 840), 1.0, false, false),
  ]) {
    testWidgets(
      'empty folder at $size / $scale RTL=$rtl stock=$stockTheme retains readable instructions and add menu',
      (tester) async {
        final temp = Directory.systemTemp.createTempSync(
          'empty_folder_layout_',
        );
        Directory('${temp.path}/docs').createSync();
        Directory('${temp.path}/support').createSync();
        final previous = PathProviderPlatform.instance;
        PathProviderPlatform.instance = _LocalPaths(temp.path);
        SettingsStorage.resetCacheForTesting();
        final c = SubscriptionController();
        final entry = SubscriptionEntry(
          list: FolderServers(
            id: 'test-empty',
            name: stockTheme
                ? 'A named folder with a longer title'
                : 'Тестовая папка',
            enabled: true,
            tagPrefix: '',
            detourPolicy: const DetourPolicy(),
            members: const [],
          ),
        );
        c.debugSetEntries([entry]);
        addTearDown(() {
          c.dispose();
          LocaleController.I.resetForTesting();
          SettingsStorage.resetCacheForTesting();
          PathProviderPlatform.instance = previous;
          temp.deleteSync(recursive: true);
        });
        await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        if (!stockTheme) {
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
          tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
        }
        addTearDown(tester.view.reset);
        final semantics = tester.ensureSemantics();
        try {
          final name =
              '${size.width.toInt()}-${stockTheme
                  ? 'stock'
                  : rtl
                  ? 'rtl'
                  : 'ltr'}';
          await tester.pumpWidget(
            RepaintBoundary(
              key: _rootKey,
              child: MaterialApp(
                theme: stockTheme
                    ? null
                    : expressiveTheme(
                        brightness: Brightness.dark,
                        amoled: true,
                      ),
                debugShowCheckedModeBanner: false,
                locale: const Locale('ru'),
                supportedLocales: const [Locale('en'), Locale('ru')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
                home: FolderDetailScreen(entry: entry, controller: c),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await _frame(tester, '$name-initial');
          expect(tester.takeException(), isNull);
          final heading = find.text(getLocalText.s('Folder is empty'));
          final instruction = find.text(
            getLocalText.s(
              'Add servers with the + button above, or long-press a standalone server on the Servers screen and choose "Move to folder…".',
            ),
          );
          expect(heading, findsOneWidget);
          expect(instruction, findsOneWidget);
          expect(heading.hitTestable(), findsOneWidget);
          expect(
            find.bySemanticsLabel(
              RegExp(RegExp.escape(getLocalText.s('Folder is empty'))),
            ),
            findsOneWidget,
          );
          if (scale == 1) {
            final viewport = tester.getRect(find.byType(FocusSafeTabBarView));
            final icon = tester.getRect(find.byIcon(Icons.folder_open));
            final guide = tester.getRect(instruction);
            expect(
              (icon.top + guide.bottom) / 2,
              closeTo(viewport.center.dy, .1),
            );
          }
          final add = find.byTooltip(getLocalText.s('Add servers'));
          expect(add.hitTestable(), findsOneWidget);
          expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
          await tester.ensureVisible(instruction);
          await _idle(tester);
          expect(instruction.hitTestable(), findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(instruction);
          final text = paragraph.text.toPlainText();
          final last = paragraph
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: text.length - 1,
                  extentOffset: text.length,
                ),
              )
              .last;
          final end = paragraph.localToGlobal(Offset(last.left, last.bottom));
          expect(
            end.dy,
            lessThanOrEqualTo(size.height - (stockTheme ? 0 : 24)),
          );
          await _frame(tester, '$name-instructions');
          // Open and dismiss the existing + menu; never choose an import action.
          await tester.tap(add);
          await _idle(tester);
          expect(
            find.text(getLocalText.s('Paste from clipboard')),
            findsOneWidget,
          );
          expect(
            find.text(getLocalText.s('Import from files…')),
            findsOneWidget,
          );
          expect(find.text(getLocalText.s('Add by URL…')), findsOneWidget);
          await tester.binding.handlePopRoute();
          await _idle(tester);
          expect(c.entries.single, same(entry));
          expect((entry.list as FolderServers).members, isEmpty);
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }
}

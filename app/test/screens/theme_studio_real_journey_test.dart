// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/main.dart' show themeNotifier;
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_stock_clips.dart';
import 'package:lxbox/screens/home/widgets/expressive_vpn_button.dart';
import 'package:lxbox/screens/home_screen.dart';
import 'package:lxbox/screens/app_settings_screen/widgets/appearance_tab.dart';
import 'package:lxbox/screens/theme_studio/app_theme_studio_services.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/ui/theme/theme_backdrop.dart';
import 'package:lxbox/ui/theme/theme_feedback_runtime.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/ui/theme/theme_feedback_preview_scope.dart';
import 'package:lxbox/widgets/home_return_observer.dart';
import 'package:lxbox/widgets/dpad_text_field_exit.dart';
import 'package:lxbox/widgets/mouse_drag_scroll_behavior.dart';
import 'package:lxbox/services/app_log.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_storage.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'real_io_pump.dart';

const _capture = String.fromEnvironment('MONETBOX_STUDIO_CAPTURE');
const _frameKey = ValueKey('studio-real-root-frame');
Finder _key(String key) => find.byKey(ValueKey(key));
bool _visible(Finder finder) => finder.hitTestable().evaluate().isNotEmpty;

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';
  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
  @override
  Future<String?> getTemporaryPath() async => path;
}

Future<void> _until(
  WidgetTester tester,
  bool Function() condition,
  String reason,
) async {
  for (var i = 0; i < 500 && !condition(); i++) {
    await realIoStep(tester, fakeTime: const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
  }
  expect(condition(), isTrue, reason: reason);
}

Future<T> _afterIo<T>(
  WidgetTester tester,
  Future<T> work,
  String reason,
) async {
  T? result;
  Object? error;
  StackTrace? trace;
  var done = false;
  unawaited(
    work.then(
      (value) {
        result = value;
        done = true;
      },
      onError: (Object failure, StackTrace stack) {
        error = failure;
        trace = stack;
        done = true;
      },
    ),
  );
  await _until(tester, () => done, reason);
  if (error != null) Error.throwWithStackTrace(error!, trace!);
  return result as T;
}

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 350));
  expect(_visible(finder), isTrue);
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pump(const Duration(milliseconds: 350));
  await _idle(tester);
}

Future<void> _frame(WidgetTester tester, String name) async {
  if (_capture.isEmpty) return;
  await _idle(tester);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frameKey),
  );
  await tester.runAsync(() async {
    Directory(_capture).createSync(recursive: true);
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final raw = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      File('$_capture/$name.png').writeAsBytesSync(
        raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
}

/// Compatibility harness for the retained private Studio codec, editor and
/// consent lifecycle. This deliberately is not LxBoxApp: the product root
/// neither renders a stored Studio theme nor exposes its editor/preview
/// runtime. The explicit test route below is not a settings destination.
class _LegacyStudioHarness extends StatefulWidget {
  const _LegacyStudioHarness();

  @override
  State<_LegacyStudioHarness> createState() => _LegacyStudioHarnessState();
}

class _LegacyStudioHarnessState extends State<_LegacyStudioHarness>
    with WidgetsBindingObserver {
  late final ThemeFeedbackRuntime _feedback;
  late Object _feedbackScene;

  Object _sceneStamp() => (
    SettingsStorage.nativePrefsGeneration.value,
    WorkspaceController.I.generation,
    WorkspaceController.I.busy,
    WorkspaceController.I.switching,
    WorkspaceController.I.restoring,
    WorkspaceStore.I.manifestEpoch,
  );

  void _feedbackSceneChanged() {
    final next = _sceneStamp();
    if (next == _feedbackScene) return;
    _feedbackScene = next;
    _feedback.sceneChanged();
  }

  @override
  void initState() {
    super.initState();
    _feedback = ThemeFeedbackRuntime(
      localState: () => themeNotifier.feedbackState,
      legacyHapticEnabled: () => HapticService.I.enabled,
      foreground:
          WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    _feedbackScene = _sceneStamp();
    themeNotifier.addListener(_feedback.policyChanged);
    WorkspaceController.I.addListener(_feedbackSceneChanged);
    SettingsStorage.nativePrefsGeneration.addListener(_feedbackSceneChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _feedback.setForeground(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SettingsStorage.nativePrefsGeneration.removeListener(_feedbackSceneChanged);
    WorkspaceController.I.removeListener(_feedbackSceneChanged);
    themeNotifier.removeListener(_feedback.policyChanged);
    _feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      themeNotifier,
      LocaleController.I,
      WorkspaceController.I,
    ]),
    builder: (context, _) => MaterialApp(
      theme: themeNotifier.themeFor(Brightness.light),
      darkTheme: themeNotifier.themeFor(
        Brightness.dark,
        amoled: themeNotifier.amoled,
      ),
      themeMode: themeNotifier.mode,
      themeAnimationDuration: Duration.zero,
      scrollBehavior: const MouseDragScrollBehavior(),
      builder: (context, child) => ThemeFeedbackScope(
        dispatcher: _feedback.dispatcher,
        refresh: _feedback.refresh,
        surfaceChanged: _feedback.surfaceChanged,
        child: ThemeFeedbackPreviewScope(
          service: _feedback,
          child: ThemeBackgroundSurface(
            image: themeNotifier.profileBackdropFor(
              Theme.of(context).brightness,
              amoled: themeNotifier.amoled,
            ),
            child: DpadTextFieldExit(child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
      locale: LocaleController.I.effective,
      supportedLocales: LocaleController.supportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      navigatorObservers: [homeReturnObserver, _feedback.navigatorObserver],
      home: HomeScreen(key: ValueKey(WorkspaceController.I.generation)),
    ),
  );
}

void main() {
  testWidgets(
    'private Studio compatibility: v1/v2 import/export/reopen and v3 explicit local feedback',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('monetbox_studio_real_');
      Directory('${temp.path}/docs').createSync();
      Directory('${temp.path}/support').createSync();
      // Existing installation with a fresh, inert configuration and no
      // external server. This is a real test filesystem fixture, not a
      // production override of configDirty or a suppressed rebuild.
      const seededConfig =
          '{"outbounds":[{"type":"direct","tag":"direct-out"}],"route":{"final":"direct-out"}}';
      final configFile = File('${temp.path}/support/singbox_config.json');
      final oldPaths = PathProviderPlatform.instance;
      final oldUsageOverride = UsageStatsStore.debugOverride;
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel(PlatformChannels.methods);
      const utils = MethodChannel(PlatformChannels.utils);
      const feedbackChannel = MethodChannel(PlatformChannels.themeFeedback);
      const streams = [
        MethodChannel(PlatformChannels.statusEvents),
        MethodChannel(PlatformChannels.ccOpenConnect),
      ];
      final nativeCalls = <String>[];
      final feedbackCalls = <String>[];
      final feedbackPlays = <Map<Object?, Object?>>[];
      final preparedClipKeys = <Set<Object?>>[];
      int latestGeneration = -1;
      int preparedGeneration = -2;
      final nativeClock = Stopwatch()..start();
      const nativeCapabilities = <String, Object>{
        'systemSoundEnabled': true,
        'systemHapticEnabled': true,
        'audibleSoundVolume': true,
        'soundSupported': true,
        'hapticSupported': true,
        'ringer': 'normal',
        'dndClear': true,
      };
      final sourceRequests = <Uri>[];
      final client = MockClient((req) async {
        sourceRequests.add(req.url);
        return http.Response('', 403);
      });
      final usage = UsageStatsStore(Directory('${temp.path}/usage'));
      final v1 = File(
        'test/fixtures/theme_studio/harbor-glass.monettheme',
      ).readAsBytesSync();
      final v2 = File(
        'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
      ).readAsBytesSync();
      var selectedBytes = v1;
      var pickerCalls = 0;
      Uint8List? exportedBytes;
      String? exportedName;
      addTearDown(tester.view.reset);
      addTearDown(() {
        tester.binding.platformDispatcher.clearAllTestValues();
        client.close();
        PathProviderPlatform.instance = oldPaths;
        UsageStatsStore.debugOverride = oldUsageOverride;
        SettingsStorage.resetCacheForTesting();
        WorkspaceStore.I.resetForTesting();
        WorkspaceController.I.resetForTesting();
        FirstRunWelcomeStore.resetForTesting();
        SharedPreferences.setMockInitialValues({});
        LocaleController.I.resetForTesting();
        AppLog.I.resetForTesting();
        DebugRegistry.I
          ..home = null
          ..sub = null
          ..autoUpdater = null
          ..ruleSetAutoUpdater = null;
        nativeClock.stop();
        for (final channel in [methods, utils, feedbackChannel, ...streams]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
        temp.deleteSync(recursive: true);
      });
      PathProviderPlatform.instance = _Paths(temp.path);
      UsageStatsStore.debugOverride = usage;
      messenger.setMockMethodCallHandler(methods, (call) async {
        nativeCalls.add(call.method);
        return switch (call.method) {
          'getConfig' => seededConfig,
          'getFilesDir' => '${temp.path}/support',
          'getVpnStatus' => 'Stopped',
          'isIgnoringBatteryOptimizations' => true,
          'requestAddTile' => 'unsupported',
          'saveConfig' => true,
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(utils, (call) async {
        if (call.method == 'pickThemeDocument') {
          pickerCalls++;
          expect((call.arguments as Map)['kind'], 'profile');
          return {'status': 'picked', 'bytes': selectedBytes};
        }
        if (call.method == 'saveThemeDocumentToDownloads') {
          final args = call.arguments as Map;
          exportedBytes = Uint8List.fromList(args['bytes'] as Uint8List);
          exportedName = args['fileName'] as String;
          return {'status': 'saved', 'name': exportedName};
        }
        return switch (call.method) {
          'checkNotificationPermission' => true,
          'hasCamera' => false,
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(feedbackChannel, (call) async {
        feedbackCalls.add(call.method);
        final args = call.arguments is Map
            ? Map<Object?, Object?>.of(call.arguments as Map)
            : const <Object?, Object?>{};
        switch (call.method) {
          case 'capabilities':
            return nativeCapabilities;
          case 'invalidate':
            latestGeneration = args['generation'] as int;
            preparedGeneration = -2;
            return null;
          case 'prepare':
            preparedGeneration = args['generation'] as int;
            expect(args['clips'], isA<Map>());
            preparedClipKeys.add(Set<Object?>.of((args['clips'] as Map).keys));
            return {
              'status': 'ready',
              'elapsedMs': nativeClock.elapsedMilliseconds,
              'capabilities': nativeCapabilities,
            };
          case 'play':
            expect(
              args['generation'],
              preparedGeneration,
              reason: 'native mock only receives prepared generation',
            );
            expect(
              args['expiresAtMs'],
              greaterThan(nativeClock.elapsedMilliseconds),
              reason: 'accepted gesture has a live monotonic deadline',
            );
            feedbackPlays.add(args);
            return {
              'sound': args.containsKey('sound') ? 'played' : 'notRequested',
              'haptic': args.containsKey('haptic') ? 'played' : 'notRequested',
            };
          default:
            return null;
        }
      });
      for (final channel in streams) {
        messenger.setMockMethodCallHandler(channel, (_) async => null);
      }
      debugPrint('STUDIO_JOURNEY setup begins');
      await tester.runAsync(() async {
        // Initialize shared serial futures in the real zone before mount.
        WorkspaceStore.I.resetForTesting();
        WorkspaceController.I.resetForTesting();
        SettingsStorage.resetCacheForTesting();
        FirstRunWelcomeStore.resetForTesting();
        AppLog.I.resetForTesting();
        SharedPreferences.setMockInitialValues({
          FirstRunWelcomeStore.markerKey: FirstRunWelcomeStore.existing,
        });
        await usage.write(const UsageStatsState(asked: true));
        for (final key in [
          SettingsStorage.updateCheckPromptVar,
          SettingsStorage.addTilePromptVar,
        ]) {
          await SettingsStorage.setVar(key, '1', flush: false);
        }
        await SettingsStorage.setNativeThemeMode('light');
        await LocaleController.I.bootstrap('en');
        await themeNotifier.load().timeout(const Duration(seconds: 10));
        await SettingsStorage.flushToDisk();
        await configFile.writeAsString(seededConfig, flush: true);
        await configFile.setLastModified(
          DateTime.now().add(const Duration(seconds: 1)),
        );
        debugPrint('STUDIO_JOURNEY appearance loaded');
        if (_capture.isNotEmpty) {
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
        }
      });
      debugPrint('STUDIO_JOURNEY setup complete');
      tester.view.physicalSize = const Size(400, 840);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.binding.platformDispatcher.platformBrightnessTestValue =
          Brightness.light;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        const RepaintBoundary(key: _frameKey, child: _LegacyStudioHarness()),
      );
      await _until(
        tester,
        () => _visible(_key('home-tab-0')) && DebugRegistry.I.sub != null,
        'real root ready',
      );
      await _idle(tester);
      DebugRegistry.I.sub!.httpClientForTesting = client;
      await _afterIo(
        tester,
        DebugRegistry.I.sub!.rehydrationDone,
        'initial saved sources bootstrapped',
      );
      await _idle(tester);
      expect(
        SettingsStorage.configDirty,
        isFalse,
        reason: 'Existing fixture has unchanged up-to-date config',
      );
      final baselineConfig = configFile.readAsBytesSync();
      final legacyScheme = Theme.of(
        tester.element(_key('home-tab-0')),
      ).colorScheme;
      expect(themeNotifier.activeProfileRef, isNull);
      final beforeNative = List<String>.of(nativeCalls);
      final beforeDirty = SettingsStorage.configDirty;

      Future<void> openStudio() async {
        await _tap(tester, _key('home-tab-3'));
        await _tap(tester, _key('settings-appearance'));
        expect(_key('settings-studio'), findsNothing);
        expect(_key('open-theme-studio'), findsNothing);
        Navigator.of(tester.element(find.byType(AppearanceTab))).push<void>(
          MaterialPageRoute(
            builder: (_) => AppThemeStudioScreen(notifier: themeNotifier),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await _until(tester, () {
          final finder = _key('studio-import');
          return _visible(finder) &&
              (finder.evaluate().single.widget as ExpressiveIconButton)
                      .onPressed !=
                  null;
        }, 'actual Studio library ready');
      }

      Future<void> importSaveApply(Uint8List bytes, int version) async {
        selectedBytes = bytes;
        final initial = themeNotifier.activeProfileRef;
        debugPrint('STUDIO_JOURNEY import v$version');
        await _tap(tester, _key('studio-import'));
        await _until(
          tester,
          () => _visible(_key('studio-editor')),
          'verified local package enters real editor',
        );
        expect(
          themeNotifier.activeProfileRef,
          initial,
          reason: 'Import is review, not apply',
        );
        final profile = (await tester.runAsync(
          () => PortableThemeCodec.decode(bytes),
        ))!;
        if (version == 2) {
          await _tap(tester, _key('studio-preview'));
          await _until(
            tester,
            () => find.byType(ExpressiveVpnButton).evaluate().isNotEmpty,
            'actual preview specimen',
          );
          final specimen = find.byType(ExpressiveVpnButton).first;
          expect(
            Theme.of(tester.element(specimen)).colorScheme.primary,
            const Color(0xff00545d),
          );
          await _frame(tester, 'actual-v2-studio-preview');
          await _back(tester);
          expect(
            themeNotifier.activeProfileRef,
            initial,
            reason: 'Preview never applies',
          );
        }
        debugPrint('STUDIO_JOURNEY save v$version');
        await _tap(tester, _key('studio-save'));
        await _until(tester, () {
          final f = _key('studio-apply');
          return _visible(f) &&
              (f.evaluate().single.widget as FilledButton).onPressed != null;
        }, 'save verified durable profile before apply');
        expect(
          themeNotifier.activeProfileRef,
          initial,
          reason: 'Save is not Apply',
        );
        debugPrint('STUDIO_JOURNEY apply v$version');
        await _tap(tester, _key('studio-apply'));
        await _until(
          tester,
          () =>
              themeNotifier.activeProfile?.name == profile.name &&
              themeNotifier.activeProfile?.wireSchemaVersion == version,
          'real notifier applies profile',
        );
        expect(
          Theme.of(tester.element(_key('studio-editor'))).colorScheme.primary,
          const Color(0xff00545d),
        );
        expect(themeNotifier.activeProfile, profile);
        // The notifier publishes the committed appearance before the editor
        // adapter rechecks the fresh workspace lease on disk. A fake-time
        // settle alone can still leave PopScope and the Back button disabled.
        bool editorReady() {
          final menu = _key('studio-editor-menu');
          final editorCanPop = find.ancestor(
            of: _key('studio-editor'),
            matching: find.byWidgetPredicate(
              (widget) => widget is PopScope<Object?> && widget.canPop,
            ),
          );
          return _visible(menu) &&
              (menu.evaluate().single.widget as ExpressiveIconButton)
                      .onPressed !=
                  null &&
              _visible(find.text('Theme applied to this workspace.')) &&
              editorCanPop.evaluate().isNotEmpty;
        }

        debugPrint(
          'STUDIO_JOURNEY apply v$version provider published, editor ready=${editorReady()}',
        );
        await _until(
          tester,
          editorReady,
          'editor acknowledges applied revision and re-enables Back',
        );
        await _idle(tester);
      }

      // A retained library can show its last row while its route operation
      // re-reads the index. Wait for the next real gesture to be enabled.
      Future<void> waitLibraryRef(ThemeProfileRef ref, String reason) async {
        expect(_key('studio-editor'), findsNothing, reason: 'Back left editor');
        expect(_key('studio-library'), findsOneWidget);
        await _until(tester, () {
          final importer = _key('studio-import');
          return _visible(_key('studio-profile-${ref.profileId}')) &&
              _visible(importer) &&
              (importer.evaluate().single.widget as ExpressiveIconButton)
                      .onPressed !=
                  null;
        }, reason);
      }

      bool feedbackActionReady(String key) {
        final button = _key(key);
        return button.evaluate().isNotEmpty &&
            (button.evaluate().single.widget as FilledButton).onPressed != null;
      }

      await openStudio();
      await importSaveApply(v1, 1);
      final oldRef = themeNotifier.activeProfileRef!;
      await _back(tester);
      await waitLibraryRef(oldRef, 'saved library shows verified v1');
      await importSaveApply(v2, 2);
      final newRef = themeNotifier.activeProfileRef!;
      expect(newRef, isNot(oldRef));
      await _until(
        tester,
        () {
          final menu = _key('studio-editor-menu');
          return _visible(menu) &&
              (menu.evaluate().single.widget as ExpressiveIconButton)
                      .onPressed !=
                  null;
        },
        'apply acknowledges the workspace transaction and unlocks editor menu',
      );
      await _tap(tester, _key('studio-editor-menu'));
      await _until(
        tester,
        () => _visible(find.text('Export')),
        'export menu visible',
      );
      await _tap(tester, find.text('Export').last);
      await _tap(tester, _key('studio-export-downloads'));
      await _until(
        tester,
        () => exportedBytes != null,
        'explicit export reaches bounded native save',
      );
      final exported = (await tester.runAsync(
        () => PortableThemeCodec.decode(exportedBytes!),
      ))!;
      expect(exported, themeNotifier.activeProfile);
      expect(exported.wireSchemaVersion, 2);
      expect(
        exportedName,
        matches(r'^monetbox-theme-[0-9a-f]{12}\.monettheme$'),
      );
      await _idle(tester);
      // Reopen the root UI and observe the actual applied v2 label and theme.
      await _back(tester); // editor -> library
      await waitLibraryRef(newRef, 'v2 saved revision remains in library');
      await _back(tester); // library -> Appearance
      await _back(tester); // Appearance -> Settings
      await _tap(tester, _key('home-tab-0'));
      await _idle(tester);
      expect(find.text('My home'), findsOneWidget);
      expect(
        Theme.of(tester.element(_key('home-tab-0'))).colorScheme.primary,
        const Color(0xff00545d),
      );
      await _frame(tester, 'actual-v2-applied-home');
      // Reload from real selection persistence (not a claim of OS process restart).
      await _afterIo(
        tester,
        themeNotifier.load(),
        'durable theme reload completes',
      );
      await _until(
        tester,
        () => themeNotifier.activeProfileRef == newRef,
        'real on-disk active reference reopened',
      );
      expect(themeNotifier.activeProfile, exported);
      await openStudio();
      await _tap(tester, _key('studio-default'));
      await _until(
        tester,
        () => themeNotifier.activeProfileRef == null,
        'explicit default clears pointer',
      );
      await _back(tester);
      await _back(tester);
      await _tap(tester, _key('home-tab-0'));
      await _idle(tester);
      expect(find.text('My home'), findsNothing);
      expect(
        Theme.of(tester.element(_key('home-tab-0'))).colorScheme,
        legacyScheme,
      );
      // v3 package uses an original, non-musical short PCM cue, rendered
      // offline through the real bounded codec. Import/Save/Apply never grant
      // device permission or play this candidate's proposal.
      final cue = (await tester.runAsync(
        () => PortableThemeCodec.decodeSound(
          ThemeFeedbackStockClips.bytes(ThemeFeedbackEarcon.tick),
        ),
      ))!;
      final proposal = ThemeFeedback(
        defaults: const ThemeFeedbackCue(
          sound: ThemeFeedbackSound.off(),
          haptic: ThemeFeedbackHaptic.off(),
        ),
        actions: {
          ThemeFeedbackAction.studioUndo: ThemeFeedbackCue(
            sound: ThemeFeedbackSound.clip(cue.sha256, volumePermille: 350),
          ),
        },
        clips: {cue.sha256: cue},
      );
      final v3Profile = exported.copyWith(
        name: 'Feedback proof',
        feedback: proposal,
      );
      final v3 = (await tester.runAsync(
        () => PortableThemeCodec.encode(v3Profile),
      ))!;
      expect(feedbackPlays, isEmpty);
      await openStudio();
      await importSaveApply(v3, 3);
      final feedbackRef = themeNotifier.activeProfileRef!;
      expect(themeNotifier.feedbackState.approved, isFalse);
      expect(themeNotifier.feedbackState.feedback, isNull);
      expect(
        feedbackPlays,
        isEmpty,
        reason: 'Imported feedback remains a proposal after actual Apply',
      );
      expect(
        preparedClipKeys.any((keys) => keys.contains(cue.sha256)),
        isFalse,
        reason:
            'Unapproved import/apply does not load candidate audio into the native bank',
      );

      Future<void> tapByKey(String name, {String? listKey}) async {
        final finder = _key(name);
        if (finder.evaluate().isEmpty && listKey != null) {
          final scrollable = find.descendant(
            of: _key(listKey),
            matching: find.byType(Scrollable),
          );
          if (scrollable.evaluate().isNotEmpty) {
            await tester.scrollUntilVisible(
              finder,
              200,
              maxScrolls: 28,
              scrollable: scrollable.first,
            );
          }
        }
        await _tap(tester, finder);
      }

      Future<void> waitBank(String reason) async {
        // A new top route can invalidate the previous native bank. Require
        // the actual mock handshake, including capability-driven generation
        // replacement, rather than bypassing runtime preparation.
        var observed = -3;
        await _until(tester, () {
          final ready =
              preparedGeneration >= 0 && preparedGeneration == latestGeneration;
          final steady = ready && observed == preparedGeneration;
          observed = ready ? preparedGeneration : -3;
          return steady;
        }, reason);
      }

      await _until(
        tester,
        () => _visible(_key('studio-feedback-after-apply')),
        'separate active feedback review is offered',
      );
      await tapByKey('studio-feedback-after-apply');
      await _until(
        tester,
        () => feedbackActionReady('feedback-enable'),
        'exact applied profile available for local review',
      );
      expect(themeNotifier.feedbackState.approved, isFalse);
      expect(feedbackPlays, isEmpty);
      await tapByKey('feedback-enable');
      await _until(
        tester,
        () =>
            themeNotifier.feedbackState.approved &&
            feedbackActionReady('feedback-disable'),
        'explicit enable grants current verified local revision',
      );
      final activation = themeNotifier.feedbackState.activationToken;
      expect(activation, isNotNull);
      expect(themeNotifier.feedbackState.feedback, proposal);
      expect(
        feedbackPlays,
        isEmpty,
        reason: 'Approval itself is never an audition',
      );
      await _back(tester); // review -> actual editor
      expect(_key('studio-feedback-review'), findsNothing);
      expect(_key('studio-editor'), findsOneWidget);
      await waitBank('approved editor route prepares verified local PCM bank');
      expect(preparedClipKeys.last, contains(cue.sha256));

      await tapByKey('studio-group-shapes', listKey: 'studio-inspector');
      await tapByKey('studio-shape-soft', listKey: 'studio-inspector');
      expect(
        feedbackPlays,
        isEmpty,
        reason: 'Only the approved Undo action, not editing, requests this cue',
      );
      final beforeUndo = feedbackPlays.length;
      await tapByKey('studio-undo');
      await _until(
        tester,
        () => feedbackPlays.length == beforeUndo + 1,
        'actual approved Undo dispatches the native cue once',
      );
      await _idle(tester);
      expect(feedbackPlays.length, beforeUndo + 1);
      expect(feedbackPlays.last['sound'], {
        'mode': 'clip',
        'sha256': cue.sha256,
        'volumePermille': 350,
      });
      expect(feedbackPlays.last.containsKey('haptic'), isFalse);

      // Explicit draft audition uses the real Studio -> root preview service,
      // not a fake editor callback. Workbench open/edit/select stays silent.
      await tapByKey('studio-group-feedback', listKey: 'studio-inspector');
      await tapByKey('studio-open-feedback', listKey: 'studio-inspector');
      await _until(
        tester,
        () => _key('feedback-group-studio').evaluate().isNotEmpty,
        'live feedback workbench opened',
      );
      await tapByKey('feedback-group-studio', listKey: 'feedback-inspector');
      await tapByKey(
        'feedback-action-studioUndo',
        listKey: 'feedback-inspector',
      );
      await waitBank('explicit draft inspector warms bank without playback');
      expect(feedbackPlays.length, beforeUndo + 1);
      // The dispatcher enforces real monotonic cooldown. Let the previous
      // short accepted cue expire naturally before deliberately auditioning.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 600)),
      );
      await tapByKey('feedback-play-sound', listKey: 'feedback-inspector');
      await _until(
        tester,
        () => feedbackPlays.length == beforeUndo + 2,
        'explicit Play reaches mock native feedback channel exactly once',
      );
      await _idle(tester);
      expect(feedbackPlays.length, beforeUndo + 2);
      expect(feedbackPlays.last['sound'], {
        'mode': 'clip',
        'sha256': cue.sha256,
        'volumePermille': 350,
      });
      await _frame(tester, 'actual-v3-feedback-review');
      await tapByKey('feedback-done');
      expect(themeNotifier.feedbackState.activationToken, activation);
      expect(themeNotifier.activeProfileRef, feedbackRef);

      await _back(tester); // editor -> library
      await waitLibraryRef(feedbackRef, 'feedback revision remains saved');
      await tapByKey('studio-manage-feedback');
      await _until(
        tester,
        () => feedbackActionReady('feedback-disable'),
        'active approved revision can be revoked',
      );
      await tapByKey('feedback-disable');
      await _until(
        tester,
        () =>
            !themeNotifier.feedbackState.approved &&
            feedbackActionReady('feedback-enable'),
        'local revoke immediately clears authorization',
      );
      expect(
        themeNotifier.activeProfileRef,
        feedbackRef,
        reason: 'Revocation preserves selected appearance',
      );
      expect(feedbackPlays.length, beforeUndo + 2);
      await _back(tester);
      expect(_key('studio-feedback-review'), findsNothing);
      expect(_key('studio-library'), findsOneWidget);
      // Revoking feedback rotates the device-local authorization selection.
      // The library keeps its card visible while reloading the fresh lease
      // from real disk; a disabled-but-hit-testable button cannot accept taps.
      await _until(
        tester,
        () {
          final button = _key('studio-default');
          return button.evaluate().isNotEmpty &&
              (button.evaluate().single.widget as OutlinedButton).onPressed !=
                  null;
        },
        'library reload acknowledges revoked feedback before default is enabled',
      );
      await _frame(tester, 'actual-v3-revoked-library');
      await tapByKey('studio-default');
      await _until(
        tester,
        () => themeNotifier.activeProfileRef == null,
        'default selection safely clears v3 appearance and feedback',
      );
      expect(themeNotifier.feedbackState.approved, isFalse);
      expect(feedbackPlays.length, beforeUndo + 2);
      await _back(tester);
      await _back(tester);
      await _tap(tester, _key('home-tab-0'));
      await _idle(tester);
      expect(
        Theme.of(tester.element(_key('home-tab-0'))).colorScheme,
        legacyScheme,
      );
      expect(feedbackPlays.length, beforeUndo + 2);

      final library = await _afterIo(
        tester,
        themeNotifier.themeProfileRepository.then(
          (repo) => repo.listProfiles(),
        ),
        'saved themes list reopens',
      );
      expect(
        library.profiles.map((row) => row.ref),
        containsAll([oldRef, newRef, feedbackRef]),
      );
      final raw = await _afterIo(
        tester,
        SettingsStorage.exportRaw().then(jsonEncode),
        'ordinary settings export completes',
      );
      for (final ref in [oldRef, newRef, feedbackRef]) {
        expect(raw, isNot(contains(ref.profileId)));
      }
      expect(raw, isNot(contains('Harbor Glass')));
      expect(raw, isNot(contains('Feedback proof')));
      expect(raw, isNot(contains(cue.sha256)));
      expect(raw, isNot(contains(activation!)));
      expect(pickerCalls, 3);
      expect(SettingsStorage.configDirty, beforeDirty);
      expect(
        configFile.readAsBytesSync(),
        baselineConfig,
        reason: 'Original config file stays byte-for-byte unchanged',
      );
      expect(sourceRequests, isEmpty);
      final lateCalls = nativeCalls.skip(beforeNative.length);
      expect(
        lateCalls.where(
          const {
            'startVPN',
            'startVpnHeadless',
            'stopVPN',
            'forceStopVPN',
            'saveConfig',
          }.contains,
        ),
        isEmpty,
        reason:
            'Theme actions do not start/stop VPN or write config after initial setup',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await _idle(tester);
    },
  );
}

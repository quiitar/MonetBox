// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show LxBoxApp, themeNotifier;
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/home_screen.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/first_run_welcome.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_consent.dart';
import 'package:lxbox/services/theme_studio/theme_workspace_selection_store.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/ui/theme/expressive_theme_extension.dart';
import 'package:lxbox/ui/theme/theme_backdrop.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/ui/theme/theme_feedback_preview_scope.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../real_io_pump.dart';

final class _StudioPaths extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _StudioPaths(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';
  @override
  Future<String?> getTemporaryPath() async => root;
}

// After mounting, Home can append work to shared provider queues from the
// fake clock. Follow both the real I/O and fake continuations instead of
// awaiting a fake-zone lock inside runAsync.
Future<T> _withIo<T>(
  WidgetTester tester,
  String step,
  Future<T> Function() task,
) async {
  late T value;
  Object? failure;
  StackTrace? trace;
  var completed = false;
  unawaited(
    Future<T>.sync(task).then<void>(
      (result) {
        value = result;
        completed = true;
      },
      onError: (Object error, StackTrace stack) {
        failure = error;
        trace = stack;
        completed = true;
      },
    ),
  );
  final clock = Stopwatch()..start();
  while (!completed && clock.elapsed < const Duration(seconds: 8)) {
    await realIoStep(tester, fakeTime: const Duration(milliseconds: 16));
  }
  expect(completed, isTrue, reason: '$step must complete');
  if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  return value;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets(
    'real app suspends saved Studio material and feedback without deleting a prior selection',
    (tester) async {
      final temp = Directory.systemTemp.createTempSync('theme-studio-root-');
      Directory('${temp.path}/docs').createSync();
      Directory('${temp.path}/support').createSync();
      final oldPaths = PathProviderPlatform.instance;
      final oldUsageOverride = UsageStatsStore.debugOverride;
      final oldBanner = WidgetsApp.debugAllowBannerOverride;
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel(PlatformChannels.methods);
      const utils = MethodChannel(PlatformChannels.utils);
      const streams = [
        MethodChannel(PlatformChannels.statusEvents),
        MethodChannel(PlatformChannels.ccOpenConnect),
      ];
      PathProviderPlatform.instance = _StudioPaths(temp.path);
      final usage = UsageStatsStore(Directory('${temp.path}/usage'));
      UsageStatsStore.debugOverride = usage;
      WidgetsApp.debugAllowBannerOverride = false;
      SharedPreferences.setMockInitialValues({});
      messenger.setMockMethodCallHandler(methods, (call) async {
        return switch (call.method) {
          'getConfig' => '{}',
          'getVpnStatus' => 'Stopped',
          'isIgnoringBatteryOptimizations' => true,
          'requestAddTile' => 'unsupported',
          'saveConfig' => true,
          _ => null,
        };
      });
      messenger.setMockMethodCallHandler(
        utils,
        (call) async => switch (call.method) {
          'checkNotificationPermission' => true,
          'hasCamera' => false,
          _ => null,
        },
      );
      for (final stream in streams) {
        messenger.setMockMethodCallHandler(stream, (_) async => null);
      }
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      addTearDown(() async {
        themeNotifier.detachForTesting();
        PathProviderPlatform.instance = oldPaths;
        UsageStatsStore.debugOverride = oldUsageOverride;
        WidgetsApp.debugAllowBannerOverride = oldBanner;
        SettingsStorage.resetCacheForTesting();
        WorkspaceController.I.resetForTesting();
        WorkspaceStore.I.resetForTesting();
        FirstRunWelcomeStore.resetForTesting();
        LocaleController.I.resetForTesting();
        SharedPreferences.setMockInitialValues({});
        DebugRegistry.I
          ..home = null
          ..sub = null
          ..autoUpdater = null
          ..ruleSetAutoUpdater = null;
        for (final channel in [methods, utils, ...streams]) {
          messenger.setMockMethodCallHandler(channel, null);
        }
        await temp.delete(recursive: true);
      });

      await tester.pump();
      final theme = (await tester.runAsync(() async {
        // resetForTesting creates a Future for the workspace queue. Do not
        // create it on the fake clock and then await it on the real I/O zone.
        WorkspaceController.I.resetForTesting();
        WorkspaceStore.I.resetForTesting();
        SettingsStorage.resetCacheForTesting();
        FirstRunWelcomeStore.resetForTesting();
        await usage.write(const UsageStatsState(asked: true));
        await SettingsStorage.setNativeThemeMode('system');
        await SettingsStorage.setVar(SettingsStorage.updateCheckPromptVar, '1');
        await SettingsStorage.setVar(SettingsStorage.addTilePromptVar, '1');
        await LocaleController.I.bootstrap('en');
        await themeNotifier.load();
        final saved = await PortableThemeCodec.decode(
          File(
            'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
          ).readAsBytesSync(),
        );
        return saved.copyWith(
          feedback: ThemeFeedback(
            actions: {
              ThemeFeedbackAction.homeConnect: const ThemeFeedbackCue(
                sound: ThemeFeedbackSound.off(),
                haptic: ThemeFeedbackHaptic.off(),
              ),
            },
          ),
        );
      }))!;
      await tester.pumpWidget(const LxBoxApp());
      await _settle(tester);

      final home = find.byType(HomeScreen, skipOffstage: false);
      final homeState = tester.state(home);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      final backdrop = find.byType(ThemeBackgroundSurface);
      final backdropElement = tester.element(backdrop);
      const draftKey = ValueKey('root-studio-route-draft');
      final draft = find.byKey(draftKey);
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: TextField(key: draftKey)),
        ),
      );
      await _settle(tester);
      await tester.enterText(draft, 'Unsaved route draft');
      FocusManager.instance.primaryFocus?.unfocus();
      await _settle(tester);
      final draftState = tester.state(draft);
      final legacy = Theme.of(tester.element(draft));
      final repo = await _withIo(
        tester,
        'Open private theme library',
        () => themeNotifier.themeProfileRepository,
      );
      final ref = await _withIo(
        tester,
        'Save profile',
        () => repo.saveNew(theme),
      );
      await _settle(tester);
      expect(Theme.of(tester.element(draft)), legacy);
      expect(tester.widget<ThemeBackgroundSurface>(backdrop).image, isNull);

      final committed = await _withIo(tester, 'Apply saved profile', () async {
        final lease = await themeNotifier.captureStudioLease();
        return themeNotifier.applyProfile(ref, lease, lease.selection.ref);
      });
      expect(committed, ThemeWorkspaceCommit.committed);
      await _settle(tester);
      final resolved = themeNotifier.resolvedProfileFor(Brightness.light)!;
      expect(resolved.colors, isNot(legacy.colorScheme));
      expect(themeNotifier.activeProfileRef, ref);

      // A prior release could have granted feedback and saved independent
      // Studio master switches. Both are now dormant, not lost or replayed.
      await _withIo(tester, 'Approve the stored feedback', () async {
        var lease = await themeNotifier.captureStudioLease();
        await themeNotifier.enableStudioFeedback(
          lease,
          ref,
          themeFeedbackDigest(theme.feedback),
        );
        lease = await themeNotifier.captureStudioLease();
        await themeNotifier.setStudioFeedbackMasters(
          lease,
          soundEnabled: false,
          hapticEnabled: false,
        );
      });
      await _settle(tester);
      expect(themeNotifier.feedbackState.approved, isTrue);
      expect(themeNotifier.feedbackState.soundEnabled, isFalse);
      expect(themeNotifier.feedbackState.hapticEnabled, isFalse);
      final activation = themeNotifier.feedbackState.activationToken;

      void expectSuspended() {
        final shown = Theme.of(tester.element(draft));
        expect(shown.colorScheme, legacy.colorScheme);
        expect(
          shown.extension<ExpressiveThemeExtension>()?.personalization,
          legacy.extension<ExpressiveThemeExtension>()?.personalization,
        );
        expect(tester.widget<ThemeBackgroundSurface>(backdrop).image, isNull);
        expect(shown.scaffoldBackgroundColor, isNot(Colors.transparent));
        expect(find.byType(ThemeFeedbackPreviewScope), findsNothing);
        final feedback = ThemeFeedbackScope.maybeOf(tester.element(draft))!;
        feedback.refresh!(tester.element(draft));
        final session = feedback.dispatcher!.session;
        expect(session.approved, isFalse);
        expect(session.proposal, isNull);
        expect(session.environment.soundMasterEnabled, isTrue);
        expect(session.environment.hapticMasterEnabled, isTrue);
        expect(tester.element(backdrop), same(backdropElement));
        expect(tester.state(find.byType(Navigator)), same(navigator));
        expect(tester.state(home), same(homeState));
        expect(tester.state(draft), same(draftState));
        expect(find.text('Unsaved route draft'), findsOneWidget);
      }

      expectSuspended();
      await _withIo(tester, 'Reload the prior selection', themeNotifier.load);
      await _settle(tester);
      expect(themeNotifier.activeProfileRef, ref);
      expect(themeNotifier.feedbackState.activationToken, activation);
      expectSuspended();

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await _settle(tester);
      final dark = themeNotifier.previewTheme(
        appearance: ExpressiveAppearance.dark,
        dynamicColor: themeNotifier.dynamicColor,
        accentPreset: themeNotifier.accentPreset,
        platformBrightness: Brightness.dark,
      );
      expect(Theme.of(tester.element(draft)).colorScheme, dark.colorScheme);
      await _withIo(
        tester,
        'Change standard appearance to AMOLED',
        () => themeNotifier.setAppearanceMode(ExpressiveAppearance.amoled),
      );
      await _settle(tester);
      expect(Theme.of(tester.element(draft)).colorScheme.surface, Colors.black);
      expect(tester.widget<ThemeBackgroundSurface>(backdrop).image, isNull);
      expect(tester.state(draft), same(draftState));

      await _withIo(
        tester,
        'Return to system mode',
        () => themeNotifier.setAppearanceMode(ExpressiveAppearance.system),
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await _settle(tester);
      expect(themeNotifier.activeProfileRef, ref);
      expect(themeNotifier.feedbackState.activationToken, activation);
      final original = await _withIo(
        tester,
        'Reopen the original revision',
        () => repo.prepareRestore(ref),
      );
      expect(original.profile, theme);
      expectSuspended();
      await tester.pumpWidget(const SizedBox.shrink());
      await _settle(tester);
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}

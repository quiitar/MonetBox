// ignore_for_file: depend_on_referenced_packages

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/home_state.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/screens/home/home_dialogs.dart';
import 'package:lxbox/screens/home_screen.dart';
import 'package:lxbox/screens/home/widgets/expressive_vpn_button.dart';
import 'package:lxbox/screens/home/widgets/vpn_dashboard_view.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/services/debug/debug_registry.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/usage_stats/usage_identity.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_dispatcher.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/home_return_observer.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalPaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _LocalPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/docs';

  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
}

final class _Clock implements ThemeFeedbackClock {
  @override
  int nowMicros = 1000000;

  void advance() => nowMicros += 1000000;
}

final class _Driver implements ThemeFeedbackDriver {
  final deliveries = <ThemeFeedbackDelivery>[];

  @override
  void invalidate(int generation) {}

  @override
  Future<ThemeFeedbackDriverResult> play(ThemeFeedbackDelivery delivery) async {
    deliveries.add(delivery);
    return const ThemeFeedbackDriverResult(
      sound: ThemeFeedbackChannelResult.played,
      haptic: ThemeFeedbackChannelResult.played,
    );
  }
}

ThemeFeedbackSession _session({required bool approved}) => ThemeFeedbackSession(
  proposal: ThemeFeedback(
    defaults: ThemeFeedbackCue(
      sound: ThemeFeedbackSound.builtIn(
        ThemeFeedbackEarcon.tick,
        volumePermille: 250,
      ),
      haptic: const ThemeFeedbackHaptic.off(),
    ),
  ),
  approved: approved,
  activationToken: Object(),
  routeToken: Object(),
  environment: const ThemeFeedbackEnvironment(
    foreground: true,
    routeVisible: true,
    systemSoundEnabled: true,
    systemHapticEnabled: true,
    audibleSoundVolume: true,
    soundSupported: true,
    hapticSupported: true,
    ringer: ThemeFeedbackRinger.normal,
    dndClear: true,
  ),
);

const _heroKey = ValueKey('expressive-vpn-button');
final _hero = find.byKey(_heroKey);

Widget _harness({
  required ThemeFeedbackDispatcher dispatcher,
  required HomeState state,
  required List<(ThemeFeedbackAction, bool)> accepted,
  bool empty = false,
  bool checking = false,
  bool preparing = false,
  bool enabled = true,
  bool signal = false,
}) => ThemeFeedbackScope(
  dispatcher: dispatcher,
  refresh: (_) {},
  child: MaterialApp(
    theme: expressiveTheme(brightness: Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: Scaffold(
      body: Builder(
        builder: (context) => VpnDashboardView(
          signal: signal,
          state: state,
          needsServer: empty,
          checkingLabel: checking ? 'Checking…' : null,
          preparing: preparing,
          onToggle: enabled
              ? () => fail('old callback called instead of accepted action')
              : null,
          onHeroAction: (action, legacyPressAttempted) {
            accepted.add((action, legacyPressAttempted));
            if (!legacyPressAttempted) {
              ThemeFeedbackScope.recordAccepted(
                context,
                action,
                stock: vpnHeroStockFeedback,
              );
            }
          },
          headerAction: const SizedBox.shrink(),
          route: const SizedBox.shrink(),
        ),
      ),
    ),
  ),
);

void main() {
  test('rendered action and fresh actual guard use distinct semantic IDs', () {
    ThemeFeedbackAction? action(
      TunnelStatus tunnel, {
      bool checking = false,
      bool preparing = false,
      bool empty = false,
      bool enabled = true,
      bool busy = false,
    }) => dashboardHeroAction(
      state: HomeState(tunnel: tunnel, busy: busy),
      checking: checking,
      preparing: preparing,
      needsServer: empty,
      enabled: enabled,
    );
    expect(action(TunnelStatus.disconnected), ThemeFeedbackAction.homeConnect);
    expect(
      action(TunnelStatus.disconnected, empty: true),
      ThemeFeedbackAction.sourceAdd,
    );
    expect(
      action(TunnelStatus.disconnected, checking: true, busy: true),
      ThemeFeedbackAction.homeCancel,
    );
    expect(action(TunnelStatus.connected), ThemeFeedbackAction.homeDisconnect);
    expect(action(TunnelStatus.connecting), isNull);
    expect(action(TunnelStatus.stopping), isNull);
    expect(
      action(TunnelStatus.unknown),
      isNull,
      reason: 'unknown native state is not permission to start a second tunnel',
    );
    expect(action(TunnelStatus.unknown, empty: true), isNull);
    expect(action(TunnelStatus.unknown, checking: true), isNull);
    expect(action(TunnelStatus.revoked), ThemeFeedbackAction.homeConnect);
    expect(action(TunnelStatus.error), ThemeFeedbackAction.homeConnect);
    expect(action(TunnelStatus.connecting, checking: true), isNull);
    expect(action(TunnelStatus.stopping, checking: true), isNull);
    expect(action(TunnelStatus.disconnected, preparing: true), isNull);
    expect(action(TunnelStatus.disconnected, busy: true), isNull);
    expect(
      action(TunnelStatus.disconnected, checking: true, enabled: false),
      isNull,
    );
  });

  test(
    'a stop confirmation is valid only for the same visible live tunnel',
    () {
      bool valid(
        TunnelStatus tunnel, {
        int epoch = 5,
        bool visible = true,
        bool busy = false,
      }) => dashboardHeroStopCanConfirm(
        state: HomeState(tunnel: tunnel, busy: busy),
        openedEpoch: 5,
        currentEpoch: epoch,
        visible: visible,
      );
      expect(valid(TunnelStatus.connected), isTrue);
      expect(valid(TunnelStatus.disconnected), isFalse);
      expect(valid(TunnelStatus.connected, epoch: 7), isFalse);
      expect(valid(TunnelStatus.connected, busy: true), isFalse);
      expect(valid(TunnelStatus.connected, visible: false), isFalse);
    },
  );

  for (final signal in [false, true]) {
    testWidgets(
      'owned hero emits only on accepted touch, canonical semantic and keyboard action (signal=$signal)',
      (tester) async {
        final driver = _Driver();
        final clock = _Clock();
        final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock)
          ..setSession(_session(approved: true));
        addTearDown(dispatcher.dispose);
        final oldEnabled = HapticService.I.enabled;
        HapticService.I.enabled = true;
        addTearDown(() => HapticService.I.enabled = oldEnabled);
        final rawCalls = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            rawCalls.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        final accepted = <(ThemeFeedbackAction, bool)>[];
        await tester.pumpWidget(
          _harness(
            dispatcher: dispatcher,
            signal: signal,
            state: HomeState(),
            accepted: accepted,
          ),
        );
        final gesture = await tester.startGesture(tester.getCenter(_hero));
        await tester.pump();
        expect(
          driver.deliveries,
          isEmpty,
          reason: 'down is never custom activation',
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(accepted, isEmpty);
        expect(driver.deliveries, isEmpty);

        final drag = await tester.startGesture(tester.getCenter(_hero));
        await drag.moveBy(const Offset(0, 48));
        await drag.up();
        await tester.pumpAndSettle();
        expect(accepted, isEmpty);
        expect(driver.deliveries, isEmpty);

        await tester.tap(_hero);
        await tester.pumpAndSettle();
        expect(accepted, [(ThemeFeedbackAction.homeConnect, false)]);
        expect(driver.deliveries.map((d) => d.action), [
          ThemeFeedbackAction.homeConnect,
        ]);

        clock.advance();
        final semantics = tester.ensureSemantics();
        try {
          final canonical = find.bySemanticsLabel('Connect');
          expect(canonical, findsOneWidget);
          tester.semantics.tap(find.semantics.byLabel('Connect'));
          await tester.pumpAndSettle();
          expect(accepted.length, 2);
          expect(driver.deliveries.length, 2);
        } finally {
          semantics.dispose();
        }

        clock.advance();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(accepted.length, 3);
        expect(driver.deliveries.length, 3);
        expect(
          rawCalls.where((call) => call.method == 'HapticFeedback.vibrate'),
          isEmpty,
          reason: 'owned feedback must not also invoke a raw legacy pulse',
        );
      },
    );
  }

  testWidgets(
    'empty, checking, moving, disabled and rapid reversal never emit wrong action',
    (tester) async {
      final driver = _Driver();
      final clock = _Clock();
      final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock)
        ..setSession(_session(approved: true));
      addTearDown(dispatcher.dispose);
      final accepted = <(ThemeFeedbackAction, bool)>[];
      Future<void> pump(
        TunnelStatus tunnel, {
        bool empty = false,
        bool checking = false,
        bool enabled = true,
        bool preparing = false,
      }) => tester.pumpWidget(
        _harness(
          dispatcher: dispatcher,
          state: HomeState(tunnel: tunnel),
          accepted: accepted,
          empty: empty,
          checking: checking,
          enabled: enabled,
          preparing: preparing,
        ),
      );
      await pump(TunnelStatus.disconnected, empty: true);
      await tester.tap(_hero);
      await tester.pumpAndSettle();
      expect(accepted.single.$1, ThemeFeedbackAction.sourceAdd);

      clock.advance();
      await pump(TunnelStatus.disconnected, checking: true);
      await tester.tap(_hero);
      await tester.pumpAndSettle();
      expect(accepted.last.$1, ThemeFeedbackAction.homeCancel);

      clock.advance();
      for (final tunnel in [TunnelStatus.connecting, TunnelStatus.stopping]) {
        await pump(tunnel);
        await tester.tap(_hero);
        await tester.pumpAndSettle();
      }
      await pump(TunnelStatus.disconnected, preparing: true);
      await tester.tap(_hero);
      await tester.pumpAndSettle();
      await pump(TunnelStatus.disconnected, enabled: false);
      await tester.tap(_hero);
      await tester.pumpAndSettle();
      expect(accepted.length, 2);

      await pump(TunnelStatus.disconnected);
      final stale = await tester.startGesture(tester.getCenter(_hero));
      await tester.pump();
      await pump(TunnelStatus.connected);
      await stale.up();
      await tester.pumpAndSettle();
      expect(
        accepted.length,
        2,
        reason: 'a connect-down must never become disconnect-up',
      );

      await pump(TunnelStatus.disconnected);
      final reversed = await tester.startGesture(tester.getCenter(_hero));
      await tester.pump();
      await pump(TunnelStatus.connecting);
      await pump(TunnelStatus.disconnected);
      await reversed.up();
      await tester.pumpAndSettle();
      expect(
        accepted.length,
        2,
        reason: 'a gesture cancelled by a pending phase remains cancelled',
      );

      clock.advance();
      await pump(TunnelStatus.connected);
      await tester.tap(_hero);
      await tester.pumpAndSettle();
      expect(accepted.last.$1, ThemeFeedbackAction.homeDisconnect);
      expect(driver.deliveries.map((d) => d.action), [
        ThemeFeedbackAction.sourceAdd,
        ThemeFeedbackAction.homeCancel,
        ThemeFeedbackAction.homeDisconnect,
      ]);
    },
  );

  testWidgets('silent Studio specimen never invokes a legacy raw haptic', (
    tester,
  ) async {
    final old = HapticService.I.enabled;
    HapticService.I.enabled = true;
    addTearDown(() => HapticService.I.enabled = old);
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    var demoTaps = 0;
    await tester.pumpWidget(
      ThemeFeedbackScope.silent(
        child: MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: Scaffold(
            body: Center(
              child: ExpressiveVpnButton(
                label: 'Connect',
                icon: Icons.power_settings_new,
                active: false,
                transitioning: false,
                onPressed: () => demoTaps++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(_hero);
    await tester.pumpAndSettle();
    expect(demoTaps, 1, reason: 'visual specimen still responds');
    expect(
      calls.where((call) => call.method == 'HapticFeedback.vibrate'),
      isEmpty,
    );
  });

  testWidgets(
    'unapproved legacy pointer feedback remains and approval change cannot duplicate',
    (tester) async {
      final driver = _Driver();
      final dispatcher = ThemeFeedbackDispatcher(
        driver: driver,
        clock: _Clock(),
      )..setSession(_session(approved: false));
      addTearDown(dispatcher.dispose);
      final old = HapticService.I.enabled;
      HapticService.I.enabled = true;
      addTearDown(() => HapticService.I.enabled = old);
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final accepted = <(ThemeFeedbackAction, bool)>[];
      await tester.pumpWidget(
        _harness(
          dispatcher: dispatcher,
          state: HomeState(),
          accepted: accepted,
        ),
      );
      final gesture = await tester.startGesture(tester.getCenter(_hero));
      await tester.pump();
      expect(
        calls.where((call) => call.method == 'HapticFeedback.vibrate'),
        hasLength(1),
      );
      expect(driver.deliveries, isEmpty);
      dispatcher.setSession(_session(approved: true));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(accepted, [(ThemeFeedbackAction.homeConnect, true)]);
      expect(
        driver.deliveries,
        isEmpty,
        reason: 'old raw press and newly approved cue cannot both play',
      );
    },
  );

  testWidgets(
    'stop warning has explicit cancel, silent dismiss and guarded stop',
    (tester) async {
      final driver = _Driver();
      final clock = _Clock();
      final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock)
        ..setSession(_session(approved: true));
      addTearDown(dispatcher.dispose);
      var valid = true;
      bool? result;
      await tester.pumpWidget(
        ThemeFeedbackScope(
          dispatcher: dispatcher,
          refresh: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showVpnStopConfirmation(
                      context,
                      5,
                      canConfirm: () => valid,
                      onConfirmed: (dialog) =>
                          ThemeFeedbackScope.recordAccepted(
                            dialog,
                            ThemeFeedbackAction.homeStop,
                            stock: vpnStopConfirmationStockFeedback,
                            legacyMaterialTap: true,
                          ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      await open();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(driver.deliveries.map((d) => d.action), [
        ThemeFeedbackAction.overlaysDialogCancel,
      ]);

      clock.advance();
      await open();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(
        driver.deliveries,
        hasLength(1),
        reason: 'implicit barrier dismissal is not explicit dialog Cancel',
      );

      await open();
      valid = false;
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(driver.deliveries, hasLength(1));

      valid = true;
      await open();
      clock.advance();
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(driver.deliveries.map((d) => d.action), [
        ThemeFeedbackAction.overlaysDialogCancel,
        ThemeFeedbackAction.homeStop,
      ]);
    },
  );

  for (final retry in [false, true]) {
    testWidgets(
      retry
          ? 'real failed Home start retry accepts connect once'
          : 'real empty Home hero opens import once without nav/add duplication',
      (tester) async {
        // Same local OS/storage stand-in as the production shell preprod journey.
        // The HomeScreen, destination controller and import picker are real.
        final temp = Directory.systemTemp.createTempSync(
          'monetbox_hero_feedback_',
        );
        final oldPaths = PathProviderPlatform.instance;
        final oldUsageOverride = UsageStatsStore.debugOverride;
        final messenger = tester.binding.defaultBinaryMessenger;
        const methods = MethodChannel(PlatformChannels.methods);
        const utils = MethodChannel(PlatformChannels.utils);
        const streams = [
          MethodChannel(PlatformChannels.statusEvents),
          MethodChannel(PlatformChannels.ccOpenConnect),
        ];
        final driver = _Driver();
        final clock = _Clock();
        final dispatcher = ThemeFeedbackDispatcher(driver: driver, clock: clock)
          ..setSession(_session(approved: true));
        addTearDown(dispatcher.dispose);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetPadding);
        addTearDown(() {
          PathProviderPlatform.instance = oldPaths;
          UsageStatsStore.debugOverride = oldUsageOverride;
          SettingsStorage.resetCacheForTesting();
          LocaleController.I.resetForTesting();
          DebugRegistry.I
            ..home = null
            ..sub = null
            ..autoUpdater = null
            ..ruleSetAutoUpdater = null;
          for (final channel in [methods, utils, ...streams]) {
            messenger.setMockMethodCallHandler(channel, null);
          }
          temp.deleteSync(recursive: true);
        });
        Directory('${temp.path}/docs').createSync();
        Directory('${temp.path}/support').createSync();
        final usage = UsageStatsStore(Directory('${temp.path}/usage'));
        PathProviderPlatform.instance = _LocalPaths(temp.path);
        UsageStatsStore.debugOverride = usage;
        SettingsStorage.resetCacheForTesting();
        SharedPreferences.setMockInitialValues({});
        final tunnelCalls = <String>[];
        messenger.setMockMethodCallHandler(methods, (call) async {
          tunnelCalls.add(call.method);
          if (retry && call.method == 'startVPN') {
            final home = DebugRegistry.I.home!;
            home.debugHandleStatusEvent(
              const TunnelStatusEvent(
                status: TunnelStatus.connecting,
                raw: 'Starting',
              ),
            );
            home.debugHandleStatusEvent(
              const TunnelStatusEvent(
                status: TunnelStatus.disconnected,
                raw: 'Stopped',
                errorReason: 'Test VPN connection refused',
              ),
            );
            return true;
          }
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
        for (final channel in streams) {
          messenger.setMockMethodCallHandler(channel, (_) async => null);
        }
        await tester.runAsync(() async {
          await usage.write(const UsageStatsState(asked: true));
          await SettingsStorage.setVar(
            SettingsStorage.updateCheckPromptVar,
            '1',
            flush: false,
          );
          await SettingsStorage.setVar(
            SettingsStorage.addTilePromptVar,
            '1',
            flush: false,
          );
          await LocaleController.I.bootstrap('en');
          if (retry) {
            // Exercise the existing pinned-config path: native refusal is real,
            // but no network/rule rebuild is needed to reproduce this UI.
            await SettingsStorage.setConfigLockedForDebug(true);
          }
        });
        tester.view.physicalSize = const Size(400, 840);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        var ownershipAndAcceptanceChecks = 0;
        await tester.pumpWidget(
          ThemeFeedbackScope(
            dispatcher: dispatcher,
            refresh: (_) => ownershipAndAcceptanceChecks++,
            child: MaterialApp(
              theme: expressiveTheme(brightness: Brightness.light),
              navigatorObservers: [homeReturnObserver],
              home: const HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(_hero.hitTestable(), findsOneWidget);
        if (retry) {
          final home = DebugRegistry.I.home!;
          home.debugSetConfigRaw(
            '{"outbounds":[{"type":"vless","tag":"Local test node"}]}',
          );
          await tester.pumpAndSettle();
          expect(home.state.configModel.nodeCount, greaterThan(0));
          await tester.tap(_hero.hitTestable());
          // Await the actual error banner, not an arbitrary sleep.
          final retryButton = find.text('Try again');
          for (
            var attempt = 0;
            attempt < 160 && retryButton.evaluate().isEmpty;
            attempt++
          ) {
            await tester.runAsync(() async {
              await Future<void>.delayed(Duration.zero);
            });
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(retryButton, findsOneWidget);
          expect(tunnelCalls.where((m) => m == 'startVPN'), hasLength(1));
          expect(driver.deliveries.map((d) => d.action), [
            ThemeFeedbackAction.homeConnect,
          ]);
          clock.advance();
          final beforeRetry = ownershipAndAcceptanceChecks;
          await tester.ensureVisible(retryButton);
          await tester.tap(retryButton);
          await tester.pump();
          expect(driver.deliveries.map((d) => d.action), [
            ThemeFeedbackAction.homeConnect,
            ThemeFeedbackAction.homeConnect,
          ]);
          expect(ownershipAndAcceptanceChecks - beforeRetry, 1);
          for (
            var attempt = 0;
            attempt < 160 &&
                tunnelCalls.where((m) => m == 'startVPN').length < 2;
            attempt++
          ) {
            await tester.runAsync(() async {
              await Future<void>.delayed(Duration.zero);
            });
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(tunnelCalls.where((m) => m == 'startVPN'), hasLength(2));
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          return;
        }
        final before = ownershipAndAcceptanceChecks;
        await tester.tap(_hero.hitTestable());
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('servers-import-sheet')),
          findsOneWidget,
        );
        expect(tunnelCalls, isNot(contains('startVPN')));
        expect(driver.deliveries.map((d) => d.action), [
          ThemeFeedbackAction.sourceAdd,
        ]);
        // One ownership check on pointer-down and one accepted action. Counting
        // the scope requests also catches duplicates hidden by driver cooldown.
        expect(ownershipAndAcceptanceChecks - before, 2);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}

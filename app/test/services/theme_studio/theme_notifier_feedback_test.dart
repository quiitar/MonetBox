import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier;
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/haptic_service.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_consent.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';
import 'package:lxbox/services/theme_studio/theme_workspace_selection_store.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const utils = MethodChannel(PlatformChannels.utils);
  late Directory root, docs;
  late ThemeProfileRepository repo;
  late ThemeNotifier notifier;
  late ThemeWorkspaceSelectionStore selections;
  late ThemeProfile profile;
  bool availability = false;
  bool oldHaptic = true;
  ThemeNotifier createNotifier() => ThemeNotifier(
    profileRepository: () async => repo,
    selectionStore: selections,
    feedbackConsent: () async =>
        ThemeFeedbackConsentStore(Directory('${root.path}/no_backup/local')),
  );
  Future<ThemeProfileRef> apply(ThemeProfile theme) async {
    final ref = await repo.saveNew(theme);
    final lease = await notifier.captureStudioLease();
    await notifier.applyProfile(ref, lease, lease.selection.ref);
    return ref;
  }

  Future<void> approve(ThemeProfileRef ref) async {
    final lease = await notifier.captureStudioLease();
    await notifier.enableStudioFeedback(
      lease,
      ref,
      themeFeedbackDigest(profile.feedback),
    );
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('theme-feedback-provider-');
    docs = await Directory('${root.path}/docs').create();
    availability = false;
    oldHaptic = HapticService.I.enabled;
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(paths, (_) async => docs.path);
    messenger.setMockMethodCallHandler(utils, (_) async => null);
    SettingsStorage.resetCacheForTesting();
    WorkspaceStore.I.resetForTesting();
    WorkspaceController.I.resetForTesting();
    selections = ThemeWorkspaceSelectionStore(
      documents: () async => docs,
      generation: () => (
        nativePrefs: SettingsStorage.nativePrefsGeneration.value,
        workspace: WorkspaceController.I.generation,
        unavailable:
            availability ||
            WorkspaceController.I.busy ||
            WorkspaceController.I.switching ||
            WorkspaceController.I.restoring,
      ),
    );
    profile =
        (await PortableThemeCodec.decode(
          File(
            'test/fixtures/theme_studio/harbor-glass-studio-v2.monettheme',
          ).readAsBytesSync(),
        )).copyWith(
          feedback: ThemeFeedback(
            defaults: const ThemeFeedbackCue(
              sound: ThemeFeedbackSound.off(),
              haptic: ThemeFeedbackHaptic.system(),
            ),
          ),
        );
    repo = ThemeProfileRepository(
      Directory('${root.path}/library'),
      validator: PortableThemeCodec.decode,
    );
    await SettingsStorage.setNativeThemeMode('system');
    await SettingsStorage.setVar(HapticService.prefsKey, 'false');
    await SettingsStorage.flushToDisk();
    HapticService.I.enabled = false;
    notifier = createNotifier();
    await notifier.load();
  });
  tearDown(() async {
    notifier.dispose();
    HapticService.I.enabled = oldHaptic;
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(utils, null);
    try {
      await root.delete(recursive: true);
    } on FileSystemException {
      // Existing app logging can finish after teardown.
    }
  });
  test(
    'actual provider never enables save or apply, separate review and reopen exact',
    () async {
      final ref = await apply(profile);
      expect(notifier.feedbackState.approved, false);
      await approve(ref);
      expect(notifier.feedbackState.approved, true);
      expect(notifier.feedbackState.feedback, profile.feedback);
      expect(HapticService.I.enabled, false);
      expect(
        await SettingsStorage.getVar(HapticService.prefsKey, 'true'),
        'false',
      );
      final exported = jsonEncode(await SettingsStorage.exportRaw());
      expect(exported, isNot(contains(ref.profileId)));
      expect(exported, isNot(contains(notifier.feedbackState.feedbackDigest!)));
      final token = notifier.feedbackState.activationToken;
      notifier.dispose();
      notifier = createNotifier();
      await notifier.load();
      expect(notifier.feedbackState.activationToken, token);
      expect(notifier.feedbackState.approved, true);
    },
  );
  test(
    'stale review and selection rejected; switch blocks synchronously',
    () async {
      final ref = await apply(profile);
      final lease = await notifier.captureStudioLease();
      await expectLater(
        notifier.enableStudioFeedback(lease, ref, '0' * 64),
        throwsA(isA<ThemeStorageException>()),
      );
      expect(notifier.feedbackState.approved, false);
      await approve(ref);
      availability = true;
      expect(notifier.feedbackState.approved, false);
      availability = false;
      final old = await notifier.captureStudioLease();
      await notifier.applyProfile(ref, old, ref);
      expect(notifier.feedbackState.approved, false);
      await expectLater(
        notifier.enableStudioFeedback(
          old,
          ref,
          themeFeedbackDigest(profile.feedback),
        ),
        throwsA(isA<ThemeStorageException>()),
      );
    },
  );
  test(
    'master axes independent, disabling and clear revoke, archive remains pinned only as appearance',
    () async {
      final ref = await apply(profile);
      await approve(ref);
      var lease = await notifier.captureStudioLease();
      await notifier.setStudioFeedbackMasters(lease, soundEnabled: false);
      expect(notifier.feedbackState.approved, true);
      expect(notifier.feedbackState.soundEnabled, false);
      expect(notifier.feedbackState.hapticEnabled, true);
      lease = await notifier.captureStudioLease();
      await notifier.disableStudioFeedback(lease);
      expect(notifier.feedbackState.approved, false);
      await approve(ref);
      expect(notifier.feedbackState.soundEnabled, false);
      lease = await notifier.captureStudioLease();
      await notifier.archiveProfile(ref, lease, ref);
      expect(notifier.feedbackState.approved, false);
      expect(notifier.activeProfileRef, null);
      expect(notifier.feedbackState.soundEnabled, false);
      expect(HapticService.I.enabled, false);
    },
  );
}

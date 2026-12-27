import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier, ThemeProfileSelectionIssue;
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';
import 'package:lxbox/services/theme_studio/theme_workspace_selection_store.dart';
import 'package:lxbox/services/workspaces/workspace_controller.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/theme_profile_cases.dart' as fixtures;

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const utils = MethodChannel(PlatformChannels.utils);
  final profile = ThemeProfile.fromJson(fixtures.fixture());
  late Directory root;
  late Directory docs;
  late ThemeProfileRepository repo;
  late ThemeNotifier notifier;
  late ThemeWorkspaceSelectionStore store;
  late _FaultWriter pointerWriter;
  late _FaultWriter indexWriter;
  int? platformAccent;
  Completer<void>? entered;
  Completer<void>? release;

  Future<ThemeProfile> validator(Uint8List bytes) async {
    final wait = release;
    if (wait != null && !(entered?.isCompleted ?? true)) {
      entered!.complete();
      await wait.future;
    }
    return ThemeProfile.fromJson(
      (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>(),
    );
  }

  ThemeNotifier createNotifier() =>
      ThemeNotifier(profileRepository: () async => repo, selectionStore: store);

  File pointer() => File('${docs.path}/monetbox_theme_selection.json');
  File settings() => File('${docs.path}/lxbox_settings.json');
  Matcher failure(ThemeStorageFailure value) =>
      isA<ThemeStorageException>().having((e) => e.failure, 'failure', value);
  Future<ThemeProfileRef> apply(ThemeProfile theme) async {
    final ref = await repo.saveNew(theme);
    final lease = await notifier.captureStudioLease();
    await notifier.applyProfile(ref, lease, lease.selection.ref);
    return ref;
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('monetbox-profile-notifier-');
    docs = await Directory('${root.path}/docs').create();
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(paths, (_) async => docs.path);
    platformAccent = null;
    messenger.setMockMethodCallHandler(
      utils,
      (call) async =>
          call.method == 'systemAccentColor' ? platformAccent : null,
    );
    SettingsStorage.resetCacheForTesting();
    WorkspaceStore.I.resetForTesting();
    WorkspaceController.I.resetForTesting();
    entered = null;
    release = null;
    pointerWriter = _FaultWriter('monetbox_theme_selection.json');
    indexWriter = _FaultWriter('index.json');
    store = ThemeWorkspaceSelectionStore(
      documents: () async => docs,
      generation: () => (
        nativePrefs: SettingsStorage.nativePrefsGeneration.value,
        workspace: WorkspaceController.I.generation,
        unavailable:
            WorkspaceController.I.busy ||
            WorkspaceController.I.switching ||
            WorkspaceController.I.restoring,
      ),
      writer: pointerWriter,
    );
    repo = ThemeProfileRepository(
      Directory('${root.path}/private-library'),
      validator: validator,
      writer: indexWriter,
    );
    notifier = createNotifier();
    await SettingsStorage.setNativeThemeMode('system');
    await SettingsStorage.setVar('amoled_dark', 'true');
    await SettingsStorage.setVar('theme_accent_preset', 'future_palette');
    await SettingsStorage.flushToDisk();
    await notifier.load();
    SettingsStorage.configDirty = false;
  });

  tearDown(() async {
    release?.complete();
    notifier.dispose();
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(utils, null);
    try {
      await root.delete(recursive: true);
    } on FileSystemException {
      // Existing app logging may complete after teardown.
    }
  });

  test(
    'save and apply are separate, legacy raw settings remain byte-exact and privacy-safe',
    () async {
      final before = await settings().readAsBytes();
      final original = notifier.createStudioDraft('Default copy');
      expect(original.appearance, ThemeAppearance.legacy);
      final ref = await repo.saveNew(profile);
      expect(notifier.activeProfileRef, null);
      expect(await pointer().exists(), false);
      final lease = await notifier.captureStudioLease();
      expect(
        await notifier.applyProfile(ref, lease, null),
        ThemeWorkspaceCommit.committed,
      );
      expect(notifier.activeProfileRef, ref);
      expect(notifier.activeProfile, profile);
      expect(
        notifier.resolvedProfileFor(Brightness.light)!.colors.primary,
        const Color(0xff00545d),
      );
      expect(
        notifier
            .resolvedProfileFor(Brightness.dark, amoled: true)!
            .colors
            .surface,
        Colors.black,
      );
      expect(await settings().readAsBytes(), before);
      expect(SettingsStorage.configDirty, false);
      final exported = jsonEncode(await SettingsStorage.exportRaw());
      expect(exported, isNot(contains(ref.profileId)));
      expect(exported, isNot(contains(profile.name)));
      expect(
        jsonEncode(await SettingsStorage.exportNativePrefsBackup()),
        isNot(contains(ref.profileId)),
      );
      final active = await notifier.captureStudioLease();
      await notifier.clearProfile(active, ref);
      expect(notifier.activeProfileRef, null);
      expect(notifier.resolvedProfileFor(Brightness.dark), null);
      expect(await settings().readAsBytes(), before);
      expect(notifier.appearanceMode, ExpressiveAppearance.system);
      expect(notifier.amoled, true);
    },
  );

  test(
    'themeFor uses the actual resolved factory and default reset matches legacy exactly',
    () async {
      final beforeLight = notifier.themeFor(Brightness.light);
      final beforeDark = notifier.themeFor(Brightness.dark, amoled: true);
      final ref = await apply(profile);
      final light = notifier.themeFor(Brightness.light);
      final dark = notifier.themeFor(Brightness.dark);
      final black = notifier.themeFor(Brightness.dark, amoled: true);
      expect(
        light.colorScheme,
        notifier.resolvedProfileFor(Brightness.light)!.colors,
      );
      expect(
        dark.colorScheme,
        notifier.resolvedProfileFor(Brightness.dark)!.colors,
      );
      expect(black.colorScheme.surface, Colors.black);
      expect(light.colorScheme.primary, const Color(0xff00545d));
      final lease = await notifier.captureStudioLease();
      await notifier.clearProfile(lease, ref);
      expect(notifier.themeFor(Brightness.light), beforeLight);
      expect(notifier.themeFor(Brightness.dark, amoled: true), beforeDark);
    },
  );

  test(
    'device profile refresh re-resolves all modes without mutating local pointer or settings',
    () async {
      final device = profile.copyWith(
        light: ThemeVariant(source: ThemeColorSource.device, seed: 0x176c78),
        dark: ThemeVariant(source: ThemeColorSource.device, seed: 0x176c78),
        clearAmoled: true,
      );
      final ref = await apply(device);
      final unresolvedDevice = notifier.resolvedProfileFor(Brightness.light)!;
      expect(unresolvedDevice.devicePaletteUnavailable, isTrue);
      final before = unresolvedDevice.colors.primary;
      final pointerBefore = await pointer().readAsBytes();
      final settingsBefore = await settings().readAsBytes();
      final refreshed = Completer<void>();
      void listener() {
        final refreshedDevice = notifier.resolvedProfileFor(Brightness.light);
        if (refreshedDevice != null &&
            refreshedDevice.colors.primary != before &&
            !refreshed.isCompleted) {
          refreshed.complete();
        }
      }

      notifier.addListener(listener);
      try {
        platformAccent = const Color(0xffa52f5b).toARGB32();
        notifier.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await refreshed.future;
        expect(
          notifier
              .resolvedProfileFor(Brightness.light)!
              .devicePaletteUnavailable,
          isFalse,
        );
        expect(notifier.activeProfileRef, ref);
        expect(
          notifier
              .resolvedProfileFor(Brightness.dark, amoled: true)!
              .colors
              .surface,
          Colors.black,
        );
        expect(await pointer().readAsBytes(), pointerBefore);
        expect(await settings().readAsBytes(), settingsBefore);
        expect(notifier.activeProfile, device);
      } finally {
        notifier.removeListener(listener);
      }
    },
  );

  test(
    'ordinary backup merge and replace cannot inject theme refs or overwrite local selection',
    () async {
      final ref = await apply(profile);
      final before = await pointer().readAsBytes();
      for (final merge in [true, false]) {
        final dropped = await SettingsStorage.replaceRaw({
          'monetbox_theme_selection': {'active': 'fake'},
          'vars': {'monetbox_theme_profile_id': 'fake'},
        }, merge: merge);
        expect(dropped, contains('monetbox_theme_selection'));
        expect(dropped, contains('vars.monetbox_theme_profile_id'));
        expect(await pointer().readAsBytes(), before);
        expect((await store.captureLease()).selection.ref, ref);
        expect(
          jsonEncode(await SettingsStorage.exportRaw()),
          isNot(contains('monetbox_theme')),
        );
      }
    },
  );

  test(
    'restart retains frozen selected revision, corrupted revision falls back without pointer rewrite',
    () async {
      final ref = await apply(profile);
      await repo.saveRevision(ref, profile.copyWith(name: 'Another edition'));
      notifier.dispose();
      notifier = createNotifier();
      await notifier.load();
      expect(notifier.activeProfile, profile);
      final before = await pointer().readAsBytes();
      final revision = File(
        '${root.path}/private-library/revisions/${ref.profileId}-${ref.revisionSha256}.json',
      );
      await revision.writeAsString('damaged');
      notifier.dispose();
      notifier = createNotifier();
      await notifier.load();
      expect(notifier.activeProfile, null);
      expect(notifier.selectedProfileRef, ref);
      expect(
        notifier.profileSelectionIssue,
        ThemeProfileSelectionIssue.unavailableRevision,
      );
      expect(await pointer().readAsBytes(), before);
    },
  );

  test(
    'all modes resolve before committing; incompatibility in inactive variant cannot apply',
    () async {
      final current = await apply(profile);
      final before = await pointer().readAsBytes();
      final invalid = profile.copyWith(
        dark: ThemeVariant(
          source: ThemeColorSource.seed,
          seed: 0x176c78,
          roles: {'primary': 0x000000, 'onPrimary': 0xffffff},
        ),
      );
      final ref = await repo.saveNew(invalid);
      final lease = await notifier.captureStudioLease();
      await expectLater(
        notifier.applyProfile(ref, lease, current),
        throwsA(failure(ThemeStorageFailure.invalidProfile)),
      );
      expect(notifier.activeProfileRef, current);
      expect(await pointer().readAsBytes(), before);
    },
  );

  test(
    'queued legacy change publishes complete new profile snapshot after pending Apply',
    () async {
      final ref = await repo.saveNew(profile);
      final lease = await notifier.captureStudioLease();
      entered = Completer<void>();
      release = Completer<void>();
      final pending = notifier.applyProfile(ref, lease, null);
      await entered!.future;
      final mode = notifier.setAppearanceMode(ExpressiveAppearance.dark);
      expect(notifier.activeProfileRef, null);
      release!.complete();
      release = null;
      await pending;
      await mode;
      expect(notifier.mode, ThemeMode.dark);
      expect(notifier.activeProfileRef, ref);
      expect(
        notifier.resolvedProfileFor(Brightness.dark)!.colors.primary,
        const Color(0xff8cdbe3),
      );
    },
  );

  test(
    'failed pointer write leaves prior durable and published profile',
    () async {
      final current = await apply(profile);
      final before = await pointer().readAsBytes();
      final second = await repo.saveNew(profile.copyWith(name: 'Second'));
      final lease = await notifier.captureStudioLease();
      pointerWriter.fail = true;
      await expectLater(
        notifier.applyProfile(second, lease, current),
        throwsA(failure(ThemeStorageFailure.writeFailed)),
      );
      expect(notifier.activeProfileRef, current);
      expect(await pointer().readAsBytes(), before);
    },
  );

  test(
    'generation changes during media validation never publish or commit stale draft',
    () async {
      final ref = await repo.saveNew(profile);
      final lease = await notifier.captureStudioLease();
      entered = Completer<void>();
      release = Completer<void>();
      final pending = notifier.applyProfile(ref, lease, null);
      await entered!.future;
      SettingsStorage.nativePrefsGeneration.value++;
      expect(notifier.isStudioLeaseCurrent(lease), isFalse);
      release!.complete();
      release = null;
      await expectLater(
        pending,
        throwsA(failure(ThemeStorageFailure.staleWorkspace)),
      );
      expect(notifier.activeProfileRef, null);
      expect(await pointer().exists(), false);
    },
  );

  test(
    'archive of current profile clears active old revision before hiding latest',
    () async {
      final current = await apply(profile);
      final latest = await repo.saveRevision(
        current,
        profile.copyWith(name: 'Edited'),
      );
      final lease = await notifier.captureStudioLease();
      final result = await notifier.archiveProfile(latest, lease, current);
      expect(result.clearedSelection, true);
      expect(result.archived, true);
      expect(notifier.activeProfileRef, null);
      expect((await repo.listProfiles()).profiles.isEmpty, true);
      expect((await repo.loadRevision(current)).profile, profile);
    },
  );

  test(
    'archived theme cannot be selected by an open library, but pinned workspace restores',
    () async {
      final ref = await apply(profile);
      await WorkspaceStore.I.saveAs('Pinned');
      await WorkspaceStore.I.saveAs('Library');
      final active = await notifier.captureStudioLease();
      final archived = await notifier.archiveProfile(ref, active, ref);
      expect(archived.archived, true);
      expect(notifier.activeProfileRef, null);
      final before = await pointer().readAsBytes();
      final stale = await notifier.captureStudioLease();
      await expectLater(
        notifier.applyProfile(ref, stale, null),
        throwsA(failure(ThemeStorageFailure.staleRevision)),
      );
      expect(notifier.activeProfileRef, null);
      expect(await pointer().readAsBytes(), before);

      await WorkspaceStore.I.load('Pinned');
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.activeProfileRef, ref);
      expect(notifier.activeProfile, profile);
      final pinned = await notifier.captureStudioLease();
      expect(
        await notifier.applyProfile(ref, pinned, ref),
        ThemeWorkspaceCommit.unchanged,
      );
    },
  );

  test(
    'open editor of a superseded revision cannot re-pin it after clearing',
    () async {
      final ref = await apply(profile);
      final next = await repo.saveRevision(ref, profile.copyWith(name: 'New'));
      final pinned = await notifier.captureStudioLease();
      expect(
        await notifier.applyProfile(ref, pinned, ref),
        ThemeWorkspaceCommit.unchanged,
      );
      final clear = await notifier.captureStudioLease();
      await notifier.clearProfile(clear, ref);
      final stale = await notifier.captureStudioLease();
      await expectLater(
        notifier.applyProfile(ref, stale, null),
        throwsA(failure(ThemeStorageFailure.staleRevision)),
      );
      expect(notifier.activeProfileRef, null);
      final latest = await notifier.captureStudioLease();
      await notifier.applyProfile(next, latest, null);
      expect(notifier.activeProfileRef, next);
    },
  );

  test(
    'stale archived revision is rejected before active pointer is cleared',
    () async {
      final current = await apply(profile);
      await repo.saveRevision(current, profile.copyWith(name: 'Edited'));
      final lease = await notifier.captureStudioLease();
      final before = await pointer().readAsBytes();
      await expectLater(
        notifier.archiveProfile(current, lease, current),
        throwsA(failure(ThemeStorageFailure.staleRevision)),
      );
      expect(notifier.activeProfileRef, current);
      expect(await pointer().readAsBytes(), before);
    },
  );

  test(
    'new workspace mode tap cannot publish previous workspace profile while reload waits',
    () async {
      final first = await apply(profile);
      await WorkspaceStore.I.saveAs('First');
      final second = await apply(profile.copyWith(name: 'Second workspace'));
      await WorkspaceStore.I.saveAs('Second');
      await WorkspaceStore.I.load('First');
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.activeProfileRef, first);

      await WorkspaceStore.I.load('Second');
      SettingsStorage.resetCacheForTesting();
      entered = Completer<void>();
      release = Completer<void>();
      SettingsStorage.nativePrefsGeneration.value++;
      await entered!.future;
      final tap = notifier.setAppearanceMode(ExpressiveAppearance.light);
      release!.complete();
      release = null;
      await tap;
      expect(notifier.mode, ThemeMode.light);
      expect(notifier.activeProfileRef, second);
    },
  );

  test(
    'uncertain committed selection is reconciled before later queued mode write',
    () async {
      final first = await apply(profile);
      final second = await repo.saveNew(
        profile.copyWith(name: 'Uncertain new'),
      );
      final lease = await notifier.captureStudioLease();
      entered = Completer<void>();
      release = Completer<void>();
      pointerWriter.uncertain = true;
      final pending = notifier.applyProfile(second, lease, first);
      final observed = expectLater(
        pending,
        throwsA(failure(ThemeStorageFailure.commitUncertain)),
      );
      await entered!.future;
      final tap = notifier.setAppearanceMode(ExpressiveAppearance.light);
      release!.complete();
      release = null;
      await observed;
      await tap;
      expect((await store.captureLease()).selection.ref, second);
      expect(notifier.activeProfileRef, second);
      expect(notifier.mode, ThemeMode.light);
    },
  );

  test(
    'archive failure after successful clear reports partial result and keeps item visible',
    () async {
      final current = await apply(profile);
      final lease = await notifier.captureStudioLease();
      indexWriter.fail = true;
      final result = await notifier.archiveProfile(current, lease, current);
      expect(result.clearedSelection, true);
      expect(result.archived, false);
      expect(result.failure, ThemeStorageFailure.writeFailed);
      expect(notifier.activeProfileRef, null);
      expect((await repo.listProfiles()).profiles.single.ref, current);
    },
  );
}

class _FaultWriter extends ThemeAtomicFileWriter {
  _FaultWriter(this.basename);
  final String basename;
  bool fail = false;
  bool uncertain = false;
  @override
  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) async {
    if (fail && file.path.endsWith('/$basename')) {
      throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
    }
    await super.write(file, bytes, beforeCommit: beforeCommit);
    if (uncertain && file.path.endsWith('/$basename')) {
      throw const ThemeStorageException(ThemeStorageFailure.commitUncertain);
    }
  }
}

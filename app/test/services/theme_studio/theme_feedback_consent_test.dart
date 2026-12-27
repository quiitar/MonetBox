import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_consent.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';
import 'package:lxbox/services/theme_studio/theme_workspace_selection_store.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';

import '../../models/theme_profile_cases.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final workspaces = WorkspaceStore.I;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory root, docs, support;
  late ThemeProfileRepository repo;
  late ThemeWorkspaceSelectionStore selections;
  late ThemeFeedbackConsentStore consent;
  late VerifiedThemeRevision revision;
  var workspaceGeneration = 0;
  var unavailable = false;
  final profile = ThemeProfile.fromJson(fixtures.fixture()).copyWith(
    feedback: ThemeFeedback(
      defaults: const ThemeFeedbackCue(
        sound: ThemeFeedbackSound.off(),
        haptic: ThemeFeedbackHaptic.system(),
      ),
    ),
  );
  ThemeWorkspaceGeneration generation() => (
    nativePrefs: 0,
    workspace: workspaceGeneration,
    unavailable: unavailable,
  );
  ThemeWorkspaceSelectionStore makeSelections() => ThemeWorkspaceSelectionStore(
    documents: () async => docs,
    generation: generation,
  );
  File getPointer() =>
      File('${docs.path}/${WorkspaceStore.themeSelectionFileName}');
  Future<ThemeFeedbackLocalState> read() async {
    final lease = await selections.captureLease();
    return selections.withFeedbackAccess(
      lease,
      (binding, _) => consent.read(binding, profile.feedback),
    );
  }

  Future<void> enable() async {
    final lease = await selections.captureLease();
    await selections.withFeedbackAccess(
      lease,
      (binding, guard) => consent.enable(binding!, profile.feedback, guard),
      activation: ThemeFeedbackActivation.renew,
      verified: revision,
    );
  }

  Future<void> select() async {
    final lease = await selections.captureLease();
    await selections.compareAndSet(lease, lease.selection.ref, revision);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('theme-feedback-consent-');
    docs = await Directory('${root.path}/docs').create();
    support = await Directory('${root.path}/support').create();
    workspaceGeneration = 0;
    unavailable = false;
    workspaces.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method.contains('Documents')) return docs.path;
          if (call.method.contains('Support')) return support.path;
          return null;
        });
    repo = ThemeProfileRepository(
      Directory('${root.path}/library'),
      validator: (bytes) async => ThemeProfile.fromJson(
        (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>(),
      ),
    );
    revision = await repo.prepareApply(await repo.saveNew(profile));
    selections = makeSelections();
    consent = ThemeFeedbackConsentStore(Directory('${root.path}/no_backup'));
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });

  test(
    'apply is never consent and explicit enable survives exact local reopen',
    () async {
      await select();
      expect((await read()).approved, isFalse);
      await enable();
      final approved = await read();
      expect(approved.approved, isTrue);
      expect(approved.feedback, profile.feedback);
      expect(approved.feedbackDigest, themeFeedbackDigest(profile.feedback));
      selections = makeSelections();
      consent = ThemeFeedbackConsentStore(Directory('${root.path}/no_backup'));
      expect((await read()).activationToken, approved.activationToken);
      expect((await read()).approved, isTrue);
    },
  );
  test(
    'explicit reapply of same revision rotates grant, clear never restores it',
    () async {
      await select();
      await enable();
      final old = (await read()).activationToken;
      await select();
      expect((await read()).approved, isFalse);
      await enable();
      expect((await read()).activationToken, isNot(old));
      final lease = await selections.captureLease();
      await selections.compareAndSet(lease, revision.ref, null);
      await select();
      expect((await read()).approved, isFalse);
    },
  );
  test(
    'copy, switching back and snapshot restore do not copy approval',
    () async {
      await select();
      await enable();
      final snapshot = await Directory('${root.path}/snapshot').create();
      await workspaces.exclusive(() => workspaces.copySceneTo(snapshot));
      final record =
          jsonDecode(
                await File(
                  '${snapshot.path}/${WorkspaceStore.themeSelectionFileName}',
                ).readAsString(),
              )
              as Map;
      expect(record['active'], revision.ref.toJson());
      expect(record['activation'], isNull);
      expect((await read()).approved, isTrue);
      await workspaces.copyTo('Clone');
      await workspaces.load('Clone');
      expect((await read()).approved, isFalse);
      await workspaces.load('Default');
      expect((await read()).approved, isFalse);
      await enable();
      await workspaces.exclusive(() => workspaces.copyToScene(snapshot));
      expect((await read()).approved, isFalse);
    },
  );
  test('rename roundtrip cannot silently resurrect old approval', () async {
    await workspaces.saveAs('One');
    await select();
    await enable();
    await workspaces.rename('One', 'Two');
    await workspaces.rename('Two', 'One');
    expect((await read()).approved, isFalse);
  });
  test(
    'stale selection cannot approve and changed workspace during durable write is rejected',
    () async {
      await select();
      final stale = await selections.captureLease();
      await select();
      await expectLater(
        selections.withFeedbackAccess(
          stale,
          (binding, guard) => consent.enable(binding!, profile.feedback, guard),
          activation: ThemeFeedbackActivation.renew,
          verified: revision,
        ),
        throwsA(isA<ThemeStorageException>()),
      );
      final live = await selections.captureLease();
      await expectLater(
        selections.withFeedbackAccess(
          live,
          (binding, guard) async {
            workspaceGeneration++;
            return consent.enable(binding!, profile.feedback, guard);
          },
          activation: ThemeFeedbackActivation.renew,
          verified: revision,
        ),
        throwsA(isA<ThemeStorageException>()),
      );
      expect((await read()).approved, isFalse);
    },
  );
  test(
    'master preferences independent, disabling activation cannot be replayed',
    () async {
      await select();
      await enable();
      final live = await selections.captureLease();
      await selections.withFeedbackAccess(
        live,
        (binding, guard) => consent.setMasters(
          binding,
          profile.feedback,
          guard,
          soundEnabled: false,
        ),
      );
      final muted = await read();
      expect(muted.soundEnabled, false);
      expect(muted.hapticEnabled, true);
      expect(muted.approved, true);
      final lease = await selections.captureLease();
      await selections.withFeedbackAccess(
        lease,
        (binding, guard) => consent.disable(guard),
        activation: ThemeFeedbackActivation.clear,
      );
      expect((await read()).approved, false);
      expect((await read()).soundEnabled, false);
      final raw = await getPointer().readAsString();
      expect(raw, isNot(contains('activation')));
    },
  );
  test(
    'write failure after explicit revoke cannot resurrect a durable grant',
    () async {
      await select();
      await enable();
      final lease = await selections.captureLease();
      final broken = ThemeFeedbackConsentStore(
        Directory('${root.path}/no_backup'),
        writer: const _BrokenWriter(),
      );
      await expectLater(
        selections.withFeedbackAccess(
          lease,
          (_, guard) => broken.disable(guard),
          activation: ThemeFeedbackActivation.clear,
        ),
        throwsA(isA<ThemeStorageException>()),
      );
      expect((await read()).approved, isFalse);
      expect(
        await File('${root.path}/no_backup/feedback-local-v1.json').exists(),
        true,
      );
    },
  );
  test(
    'linked private state directory falls closed; explicit opt-in cannot write outside',
    () async {
      await select();
      final target = await Directory('${root.path}/outside').create();
      await Link('${root.path}/linked').create(target.path);
      final linked = ThemeFeedbackConsentStore(
        Directory('${root.path}/linked'),
      );
      final lease = await selections.captureLease();
      await expectLater(
        selections.withFeedbackAccess(
          lease,
          (binding, guard) => linked.enable(binding!, profile.feedback, guard),
          activation: ThemeFeedbackActivation.renew,
          verified: revision,
        ),
        throwsA(isA<ThemeStorageException>()),
      );
      expect(await target.list().isEmpty, true);
      expect((await read()).approved, false);
    },
  );
  test(
    'damaged private grant never supplies media or unmuted custom defaults',
    () async {
      await select();
      await enable();
      await File(
        '${root.path}/no_backup/feedback-local-v1.json',
      ).writeAsString('corrupt');
      final state = await read();
      expect(state.approved, false);
      expect(state.feedback, isNull);
      expect(state.soundEnabled, false);
      expect(state.hapticEnabled, false);
    },
  );
  test('same feedback in a different saved revision requires review', () async {
    await select();
    await enable();
    final next = await repo.prepareApply(
      await repo.saveRevision(
        revision.ref,
        profile.copyWith(name: 'New revision'),
      ),
    );
    final lease = await selections.captureLease();
    await selections.compareAndSet(lease, revision.ref, next);
    expect((await read()).approved, false);
  });
}

final class _BrokenWriter extends ThemeAtomicFileWriter {
  const _BrokenWriter();
  @override
  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) async {
    throw const ThemeStorageException(ThemeStorageFailure.writeFailed);
  }
}

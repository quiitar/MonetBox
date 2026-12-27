import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/services/theme_studio/theme_profile_repository.dart';
import 'package:lxbox/services/theme_studio/theme_workspace_selection_store.dart';
import 'package:lxbox/services/workspaces/workspace_store.dart';

import '../../models/theme_profile_cases.dart' as fixtures;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = WorkspaceStore.I;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory root;
  late Directory docs;
  late Directory support;
  late ThemeProfileRepository repo;
  late ThemeWorkspaceSelectionStore selection;
  late int nativeGeneration;
  late int workspaceGeneration;
  late bool busy;
  final profile = ThemeProfile.fromJson(fixtures.fixture());

  ThemeWorkspaceGeneration generation() => (
    nativePrefs: nativeGeneration,
    workspace: workspaceGeneration,
    unavailable: busy,
  );
  ThemeWorkspaceSelectionStore createSelection({
    ThemeAtomicFileWriter? writer,
  }) => ThemeWorkspaceSelectionStore(
    documents: () async => docs,
    generation: generation,
    writer: writer ?? const ThemeAtomicFileWriter(),
  );
  File pointer() => File('${docs.path}/monetbox_theme_selection.json');
  File settings() => File('${docs.path}/lxbox_settings.json');
  const legacy =
      '{"vars":{"amoled_dark":"false","theme_accent_preset":"old-invalid"},"native_prefs":{"dynamic_color":false}}';
  Future<VerifiedThemeRevision> prepare(ThemeProfile theme) async =>
      repo.prepareApply(await repo.saveNew(theme));
  Matcher failure(ThemeStorageFailure code) =>
      isA<ThemeStorageException>().having((e) => e.failure, 'failure', code);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('monetbox-theme-scene-');
    docs = await Directory('${root.path}/docs').create();
    support = await Directory('${root.path}/support').create();
    nativeGeneration = 0;
    workspaceGeneration = 0;
    busy = false;
    store.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method.contains('Documents')) return docs.path;
          if (call.method.contains('Support')) return support.path;
          return null;
        });
    repo = ThemeProfileRepository(
      Directory('${root.path}/private-library'),
      validator: (bytes) async => ThemeProfile.fromJson(
        (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>(),
      ),
    );
    selection = createSelection();
    await settings().writeAsString(legacy);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    try {
      await root.delete(recursive: true);
    } on FileSystemException {
      // Existing workspace logging can finish in the background.
    }
  });

  test(
    'legacy sidecar absent, read and clear are byte-identical no-op',
    () async {
      final lease = await selection.captureLease();
      expect(lease.selection.kind, ThemeWorkspaceSelectionKind.defaultTheme);
      expect(
        await selection.compareAndSet(lease, null, null),
        ThemeWorkspaceCommit.unchanged,
      );
      expect(await pointer().exists(), false);
      expect(await settings().readAsString(), legacy);
      expect(await store.manifestExists(), false);
    },
  );

  test(
    'save never applies; verified revision atomic apply then reset preserves all legacy bytes',
    () async {
      final verified = await prepare(profile);
      expect(await pointer().exists(), false);
      final lease = await selection.captureLease();
      expect(
        await selection.compareAndSet(lease, null, verified),
        ThemeWorkspaceCommit.committed,
      );
      final reopened = createSelection();
      final active = await reopened.captureLease();
      expect(active.selection.ref, verified.ref);
      expect(await settings().readAsString(), legacy);
      expect(
        await reopened.compareAndSet(active, verified.ref, null),
        ThemeWorkspaceCommit.committed,
      );
      expect(
        (await reopened.captureLease()).selection.kind,
        ThemeWorkspaceSelectionKind.defaultTheme,
      );
      expect(await settings().readAsString(), legacy);
    },
  );

  test(
    'workspace copies pin independent revisions and restore legacy slot without pointer',
    () async {
      await store.saveAs('Legacy');
      await store.copyTo('Empty');
      final first = await prepare(profile);
      final initial = await selection.captureLease();
      await selection.compareAndSet(initial, null, first);
      await store.copyTo('Pinned');
      await store.saveAs('Custom');
      final newer = await repo.saveRevision(
        first.ref,
        profile.copyWith(name: 'Edited'),
      );
      final edited = await repo.prepareApply(newer);
      final active = await selection.captureLease();
      await selection.compareAndSet(active, first.ref, edited);
      await store.copyTo('Edited');
      expect(await store.load('Empty'), true);
      expect(await pointer().exists(), false);
      expect((await selection.captureLease()).selection.ref, null);
      expect(await store.load('Pinned'), true);
      expect((await selection.captureLease()).selection.ref, first.ref);
      expect(await store.load('Edited'), true);
      expect((await selection.captureLease()).selection.ref, newer);
      expect((await repo.loadRevision(first.ref)).profile, profile);
    },
  );

  test(
    'rename/saveAs ABA invalidates stale lease even without generation change',
    () async {
      await store.saveAs('A');
      final lease = await selection.captureLease();
      await store.rename('A', 'B');
      await store.rename('B', 'A');
      final prepared = await prepare(profile);
      await expectLater(
        selection.compareAndSet(lease, null, prepared),
        throwsA(failure(ThemeStorageFailure.staleWorkspace)),
      );
      expect(await pointer().exists(), false);
    },
  );

  test(
    'native generation changes before rename; prior pointer remains intact',
    () async {
      final first = await prepare(profile);
      final initial = await selection.captureLease();
      await selection.compareAndSet(initial, null, first);
      final before = await pointer().readAsBytes();
      final racing = createSelection(
        writer: _BeforeCommitWriter(() => nativeGeneration++),
      );
      final lease = await racing.captureLease();
      final newer = await prepare(profile.copyWith(name: 'New'));
      await expectLater(
        racing.compareAndSet(lease, first.ref, newer),
        throwsA(failure(ThemeStorageFailure.staleWorkspace)),
      );
      expect(await pointer().readAsBytes(), before);
    },
  );

  test('CAS stale active ref cannot overwrite a newer selection', () async {
    final older = await selection.captureLease();
    final fresh = await selection.captureLease();
    final first = await prepare(profile);
    await selection.compareAndSet(fresh, null, first);
    final newer = await prepare(profile.copyWith(name: 'Other'));
    await expectLater(
      selection.compareAndSet(older, null, newer),
      throwsA(failure(ThemeStorageFailure.selectionChanged)),
    );
    expect((await selection.captureLease()).selection.ref, first.ref);
  });

  test(
    'corrupt or duplicate pointer remains unchanged until explicit reset',
    () async {
      const corrupt = '{"schemaVersion":1,"active":null,"active":null}';
      await pointer().writeAsString(corrupt);
      final lease = await selection.captureLease();
      expect(lease.selection.kind, ThemeWorkspaceSelectionKind.corrupt);
      expect(await pointer().readAsString(), corrupt);
      await selection.compareAndSet(lease, null, null);
      expect(
        (await selection.captureLease()).selection.kind,
        ThemeWorkspaceSelectionKind.defaultTheme,
      );
      expect(await settings().readAsString(), legacy);
    },
  );

  test(
    'bounded pointer follows snapshots and oversized corruption remains invalid',
    () async {
      final first = await prepare(profile);
      await selection.compareAndSet(
        await selection.captureLease(),
        null,
        first,
      );
      final snapshot = Directory('${root.path}/snapshot');
      await store.exclusive(() => store.copySceneTo(snapshot));
      await selection.compareAndSet(
        await selection.captureLease(),
        first.ref,
        null,
      );
      await store.exclusive(() => store.copyToScene(snapshot));
      expect((await selection.captureLease()).selection.ref, first.ref);
      await pointer().writeAsString('x' * 5000);
      await store.copyTo('Broken');
      final copy = File(
        '${(await store.slotDirForTesting('Broken')).path}/monetbox_theme_selection.json',
      );
      expect(
        await copy.length(),
        ThemeWorkspaceSelectionStore.maxSelectionBytes + 1,
      );
      expect(
        (await selection.captureLease()).selection.kind,
        ThemeWorkspaceSelectionKind.corrupt,
      );
      expect(await pointer().length(), 5000);
    },
  );

  test('busy or pending workspace cannot issue a writable lease', () async {
    busy = true;
    await expectLater(
      selection.captureLease(),
      throwsA(failure(ThemeStorageFailure.staleWorkspace)),
    );
    busy = false;
    await File('${docs.path}/workspaces.json').writeAsString(
      '{"version":1,"current":"Default","slots":[],"pending":{"op":"load","target":"Other"}}',
    );
    await expectLater(
      selection.captureLease(),
      throwsA(failure(ThemeStorageFailure.staleWorkspace)),
    );
  });
}

class _BeforeCommitWriter extends ThemeAtomicFileWriter {
  _BeforeCommitWriter(this.action);
  final void Function() action;
  @override
  Future<void> write(
    File file,
    Uint8List bytes, {
    void Function()? beforeCommit,
  }) => super.write(
    file,
    bytes,
    beforeCommit: () {
      action();
      beforeCommit?.call();
    },
  );
}

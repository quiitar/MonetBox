import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../workspaces/workspace_store.dart';
import 'theme_profile_repository.dart' show VerifiedThemeRevision;
import 'theme_storage.dart';
import 'theme_selection_pointer.dart';

export 'theme_storage.dart'
    show ThemeProfileRef, ThemeStorageException, ThemeStorageFailure;

typedef ThemeWorkspaceGeneration = ({
  int nativePrefs,
  int workspace,
  bool unavailable,
});

enum ThemeWorkspaceSelectionKind { defaultTheme, profile, corrupt }

final class ThemeWorkspaceSelection {
  const ThemeWorkspaceSelection._(
    this.kind,
    this.ref,
    this._fingerprint, [
    this._activation,
  ]);
  final ThemeWorkspaceSelectionKind kind;
  final ThemeProfileRef? ref;
  final String? _fingerprint;
  final String? _activation;

  bool sameSelection(ThemeWorkspaceSelection other) =>
      kind == other.kind &&
      ref == other.ref &&
      _fingerprint == other._fingerprint;
}

/// Short-lived scene lease. The originating scene is checked under the same
/// lock that serializes workspace and snapshot copies, not inferred from a
/// UI label or an optimistically published appearance.
final class ThemeWorkspaceLease {
  const ThemeWorkspaceLease._(
    this._owner,
    this._scene,
    this._manifestEpoch,
    this._generation,
    this.selection,
  );
  final ThemeWorkspaceSelectionStore _owner;
  final String _scene;
  final int _manifestEpoch;
  final ThemeWorkspaceGeneration _generation;
  final ThemeWorkspaceSelection selection;
}

enum ThemeFeedbackActivation { preserve, renew, clear }

/// Stable only for this one live local activation. Not a portable grant.
final class ThemeFeedbackSelectionBinding {
  const ThemeFeedbackSelectionBinding._(
    this.ref,
    this.activationToken,
    this.sceneDigest,
  );
  final ThemeProfileRef ref;
  final String activationToken;
  final String sceneDigest;
}

enum ThemeWorkspaceCommit {
  unchanged,
  committed,

  /// The rename succeeded in the original scene, but the generation changed
  /// during readback. Do not publish this result globally or claim rollback.
  committedWorkspaceChanged,
}

/// Local sidecar only: never multiplex theme IDs or bytes into SettingsStorage,
/// native prefs, vars, telemetry or portable application backups.
final class ThemeWorkspaceSelectionStore {
  ThemeWorkspaceSelectionStore({
    required Future<Directory> Function() documents,
    required ThemeWorkspaceGeneration Function() generation,
    WorkspaceStore? workspaces,
    ThemeAtomicFileWriter writer = const ThemeAtomicFileWriter(),
  }) : _documents = documents,
       _generation = generation,
       _workspaces = workspaces ?? WorkspaceStore.I,
       _writer = writer;

  static const maxSelectionBytes = WorkspaceStore.themeSelectionMaxBytes;
  final Future<Directory> Function() _documents;
  final ThemeWorkspaceGeneration Function() _generation;
  final WorkspaceStore _workspaces;
  final ThemeAtomicFileWriter _writer;

  Future<File> _file() async => File(
    '${(await _documents()).path}/${WorkspaceStore.themeSelectionFileName}',
  );

  /// A new lease never changes a legacy installation or repairs a corrupt
  /// pointer. Consumers may display the known-safe default plus a warning.
  Future<ThemeWorkspaceLease> captureLease() => _workspaces.exclusive(() async {
    final generation = _generation();
    if (generation.unavailable) _stale();
    final scene = await _workspaces.settledSceneName();
    if (scene == null) _stale();
    final epoch = _workspaces.manifestEpoch;
    final selection = await _read(await _file());
    if (generation != _generation() || epoch != _workspaces.manifestEpoch) {
      _stale();
    }
    return ThemeWorkspaceLease._(this, scene, epoch, generation, selection);
  });

  /// For provider publication after any async operation. Selection CAS also
  /// verifies the exact present pointer and actual manifest name under lock.
  bool isCurrent(ThemeWorkspaceLease lease) =>
      identical(lease._owner, this) &&
      lease._manifestEpoch == _workspaces.manifestEpoch &&
      lease._generation == _generation() &&
      !lease._generation.unavailable;

  Future<ThemeWorkspaceCommit> compareAndSet(
    ThemeWorkspaceLease lease,
    ThemeProfileRef? expected,
    VerifiedThemeRevision? next,
  ) => _workspaces.exclusive(() async {
    if (!isCurrent(lease) ||
        await _workspaces.settledSceneName() != lease._scene) {
      _stale();
    }
    final file = await _file();
    final current = await _read(file);
    if (!isCurrent(lease)) _stale();
    if (expected != lease.selection.ref ||
        !current.sameSelection(lease.selection)) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    final feedback = next?.profile.feedback;
    final needsActivation = feedback != null && !feedback.isEmpty;
    if (!needsActivation &&
        current._activation == null &&
        current.kind != ThemeWorkspaceSelectionKind.corrupt &&
        current.ref == next?.ref) {
      return ThemeWorkspaceCommit.unchanged;
    }
    if (current.kind == ThemeWorkspaceSelectionKind.corrupt &&
        current._fingerprint == null) {
      // Unreadable/non-file state must not be blindly overwritten.
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    final bytes = ThemeSelectionPointer(
      next?.ref,
      needsActivation ? themeRandomId() : null,
    ).encode();
    if (bytes.length > maxSelectionBytes) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidReference);
    }
    await _writer.write(
      file,
      bytes,
      beforeCommit: () {
        // Runs synchronously immediately before the atomic rename. The
        // workspace lock prevents a concurrent manifest/scene replacement.
        if (!isCurrent(lease)) _stale();
      },
    );
    return isCurrent(lease)
        ? ThemeWorkspaceCommit.committed
        : ThemeWorkspaceCommit.committedWorkspaceChanged;
  });

  /// Serialize a separate feedback approval/read with workspace changes and
  /// selection CAS. A renewed activation may commit even if the subsequent
  /// consent write fails: it invalidates every older grant by construction.
  Future<T> withFeedbackAccess<T>(
    ThemeWorkspaceLease lease,
    Future<T> Function(ThemeFeedbackSelectionBinding?, bool Function())
    action, {
    ThemeFeedbackActivation activation = ThemeFeedbackActivation.preserve,
    VerifiedThemeRevision? verified,
  }) => _workspaces.exclusive(() async {
    if (!isCurrent(lease) ||
        await _workspaces.settledSceneName() != lease._scene) {
      _stale();
    }
    final file = await _file();
    final current = await _read(file);
    if (!isCurrent(lease)) _stale();
    if (!current.sameSelection(lease.selection)) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    var token = current._activation;
    if (activation == ThemeFeedbackActivation.renew) {
      if (verified == null ||
          verified.ref != current.ref ||
          verified.profile.feedback.isEmpty) {
        throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
      }
      token = themeRandomId();
    } else if (activation == ThemeFeedbackActivation.clear) {
      token = null;
    }
    if (token != current._activation) {
      await _writer.write(
        file,
        ThemeSelectionPointer(current.ref, token).encode(),
        beforeCommit: () {
          if (!isCurrent(lease)) _stale();
        },
      );
    }
    if (!isCurrent(lease)) _stale();
    final binding = token == null || current.ref == null
        ? null
        : ThemeFeedbackSelectionBinding._(
            current.ref!,
            token,
            themeDigest(Uint8List.fromList(utf8.encode(lease._scene))),
          );
    final result = await action(binding, () => isCurrent(lease));
    if (!isCurrent(lease)) _stale();
    return result;
  });

  Never _stale() =>
      throw const ThemeStorageException(ThemeStorageFailure.staleWorkspace);

  Future<ThemeWorkspaceSelection> _read(File file) async {
    RandomAccessFile? handle;
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        return const ThemeWorkspaceSelection._(
          ThemeWorkspaceSelectionKind.defaultTheme,
          null,
          null,
        );
      }
      if (type != FileSystemEntityType.file) {
        return const ThemeWorkspaceSelection._(
          ThemeWorkspaceSelectionKind.corrupt,
          null,
          null,
        );
      }
      handle = await file.open();
      final bytes = await handle.read(maxSelectionBytes + 1);
      final fingerprint = themeDigest(bytes);
      if (bytes.length > maxSelectionBytes) {
        // Compare bounded prefix plus metadata for corruption. An explicit
        // Reset may replace this invalid pointer, without reading arbitrarily
        // large data or implicitly falling back to another workspace.
        final stat = await file.stat();
        return ThemeWorkspaceSelection._(
          ThemeWorkspaceSelectionKind.corrupt,
          null,
          '$fingerprint:${stat.size}:${stat.modified.microsecondsSinceEpoch}',
        );
      }
      try {
        final pointer = ThemeSelectionPointer.decode(bytes);
        return ThemeWorkspaceSelection._(
          pointer.ref == null
              ? ThemeWorkspaceSelectionKind.defaultTheme
              : ThemeWorkspaceSelectionKind.profile,
          pointer.ref,
          fingerprint,
          pointer.activation,
        );
      } catch (_) {
        return ThemeWorkspaceSelection._(
          ThemeWorkspaceSelectionKind.corrupt,
          null,
          fingerprint,
        );
      }
    } catch (_) {
      return const ThemeWorkspaceSelection._(
        ThemeWorkspaceSelectionKind.corrupt,
        null,
        null,
      );
    } finally {
      try {
        await handle?.close();
      } catch (_) {}
    }
  }
}

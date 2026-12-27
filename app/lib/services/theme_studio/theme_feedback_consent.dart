import 'dart:io';

import '../../models/theme_feedback.dart';
import 'theme_storage.dart';
import 'theme_workspace_selection_store.dart'
    show ThemeFeedbackSelectionBinding;

String themeFeedbackDigest(ThemeFeedback feedback) =>
    themeDigest(canonicalThemeJson(feedback.toJson()));

/// In-memory projection. The proposal is present only after a locally
/// authorized, exact, verified activation. Master axes never mutate legacy
/// HapticService preferences; the dispatcher combines both policies.
final class ThemeFeedbackLocalState {
  const ThemeFeedbackLocalState._({
    required this.soundEnabled,
    required this.hapticEnabled,
    this.feedback,
    this.activationToken,
    this.feedbackDigest,
  });

  static const defaults = ThemeFeedbackLocalState._(
    soundEnabled: true,
    hapticEnabled: true,
  );
  static const unavailable = ThemeFeedbackLocalState._(
    soundEnabled: false,
    hapticEnabled: false,
  );
  final bool soundEnabled;
  final bool hapticEnabled;
  final ThemeFeedback? feedback;
  final String? activationToken;
  final String? feedbackDigest;
  bool get approved => feedback != null && activationToken != null;

  ThemeFeedbackLocalState withoutApproval() => approved
      ? ThemeFeedbackLocalState._(
          soundEnabled: soundEnabled,
          hapticEnabled: hapticEnabled,
        )
      : this;
  @override
  bool operator ==(Object other) =>
      other is ThemeFeedbackLocalState &&
      soundEnabled == other.soundEnabled &&
      hapticEnabled == other.hapticEnabled &&
      activationToken == other.activationToken &&
      feedbackDigest == other.feedbackDigest;
  @override
  int get hashCode =>
      Object.hash(soundEnabled, hapticEnabled, activationToken, feedbackDigest);
}

final class _Grant {
  const _Grant(
    this.ref,
    this.activation,
    this.sceneDigest,
    this.feedbackDigest,
  );
  factory _Grant.forProposal(
    ThemeFeedbackSelectionBinding binding,
    ThemeFeedback feedback,
  ) => _Grant(
    binding.ref,
    binding.activationToken,
    binding.sceneDigest,
    themeFeedbackDigest(feedback),
  );
  final ThemeProfileRef ref;
  final String activation, sceneDigest, feedbackDigest;
  bool matches(
    ThemeFeedbackSelectionBinding? binding,
    ThemeFeedback? feedback,
  ) =>
      binding != null &&
      feedback != null &&
      !feedback.isEmpty &&
      ref == binding.ref &&
      activation == binding.activationToken &&
      sceneDigest == binding.sceneDigest &&
      feedbackDigest == themeFeedbackDigest(feedback);
  Map<String, Object?> toJson() => {
    'ref': ref.toJson(),
    'activation': activation,
    'sceneDigest': sceneDigest,
    'feedbackDigest': feedbackDigest,
  };
  factory _Grant.fromJson(Map<String, Object?> raw) {
    if (raw.length != 4 ||
        raw['activation'] is! String ||
        raw['sceneDigest'] is! String ||
        raw['feedbackDigest'] is! String ||
        !validHex(raw['activation'] as String, 32) ||
        !validHex(raw['sceneDigest'] as String, 64) ||
        !validHex(raw['feedbackDigest'] as String, 64)) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    return _Grant(
      ThemeProfileRef.fromJson((raw['ref'] as Map).cast<String, Object?>()),
      raw['activation'] as String,
      raw['sceneDigest'] as String,
      raw['feedbackDigest'] as String,
    );
  }
}

final class _LocalRecord {
  const _LocalRecord(this.sound, this.haptic, this.grant);
  final bool sound, haptic;
  final _Grant? grant;
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'soundEnabled': sound,
    'hapticEnabled': haptic,
    'grant': grant?.toJson(),
  };
  ThemeFeedbackLocalState project(
    ThemeFeedbackSelectionBinding? binding,
    ThemeFeedback? feedback,
  ) {
    final approved = grant?.matches(binding, feedback) ?? false;
    return ThemeFeedbackLocalState._(
      soundEnabled: sound,
      hapticEnabled: haptic,
      feedback: approved ? feedback : null,
      activationToken: approved ? grant!.activation : null,
      feedbackDigest: approved ? grant!.feedbackDigest : null,
    );
  }
}

/// One tiny app-private no_backup record. Never contains media, labels,
/// portable profile contents, raw workspace names or settings/backup data.
/// All access in production is serialized by withFeedbackAccess under the
/// same workspace lock as selection replacement. Failed reads fail closed.
final class ThemeFeedbackConsentStore {
  ThemeFeedbackConsentStore(
    this._directory, {
    ThemeAtomicFileWriter writer = const ThemeAtomicFileWriter(),
  }) : _writer = writer;
  final Directory _directory;
  final ThemeAtomicFileWriter _writer;
  static const _maxBytes = 2048;
  File get _file => File('${_directory.path}/feedback-local-v1.json');

  Future<_LocalRecord> _record() async {
    final type = await FileSystemEntity.type(
      _directory.path,
      followLinks: false,
    );
    if (type != FileSystemEntityType.directory &&
        type != FileSystemEntityType.notFound) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    final bytes = await readThemeFile(_file, _maxBytes);
    if (bytes == null) return const _LocalRecord(true, true, null);
    final raw = decodeStoredThemeJson(bytes);
    if (raw.length != 4 ||
        raw['schemaVersion'] is! int ||
        raw['schemaVersion'] != 1 ||
        raw['soundEnabled'] is! bool ||
        raw['hapticEnabled'] is! bool ||
        !raw.containsKey('grant')) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    final grant = raw['grant'];
    return _LocalRecord(
      raw['soundEnabled'] as bool,
      raw['hapticEnabled'] as bool,
      grant == null
          ? null
          : _Grant.fromJson((grant as Map).cast<String, Object?>()),
    );
  }

  Future<ThemeFeedbackLocalState> read(
    ThemeFeedbackSelectionBinding? binding,
    ThemeFeedback? feedback,
  ) async {
    try {
      return (await _record()).project(binding, feedback);
    } catch (_) {
      return ThemeFeedbackLocalState.unavailable;
    }
  }

  Future<_LocalRecord> _writable() async {
    // Never adopt a malformed grant. A subsequent explicit confirmation may
    // replace a bounded invalid record with muted axes, not enable by default.
    try {
      return await _record();
    } catch (_) {
      return const _LocalRecord(false, false, null);
    }
  }

  Future<void> _commit(_LocalRecord record, bool Function() current) async {
    void check() {
      if (!current()) {
        throw const ThemeStorageException(ThemeStorageFailure.staleWorkspace);
      }
    }

    final directoryType = await FileSystemEntity.type(
      _directory.path,
      followLinks: false,
    );
    if (directoryType != FileSystemEntityType.directory &&
        directoryType != FileSystemEntityType.notFound) {
      throw const ThemeStorageException(ThemeStorageFailure.corruptStore);
    }
    check();
    await _writer.write(
      _file,
      canonicalThemeJson(record.toJson()),
      beforeCommit: check,
    );
    check();
  }

  Future<ThemeFeedbackLocalState> enable(
    ThemeFeedbackSelectionBinding binding,
    ThemeFeedback feedback,
    bool Function() current,
  ) async {
    if (feedback.isEmpty) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
    }
    final prior = await _writable();
    final next = _LocalRecord(
      prior.sound,
      prior.haptic,
      _Grant.forProposal(binding, feedback),
    );
    await _commit(next, current);
    return next.project(binding, feedback);
  }

  Future<ThemeFeedbackLocalState> disable(bool Function() current) async {
    final prior = await _writable();
    final next = _LocalRecord(prior.sound, prior.haptic, null);
    await _commit(next, current);
    return next.project(null, null);
  }

  Future<ThemeFeedbackLocalState> setMasters(
    ThemeFeedbackSelectionBinding? binding,
    ThemeFeedback? feedback,
    bool Function() current, {
    bool? soundEnabled,
    bool? hapticEnabled,
  }) async {
    final prior = await _writable();
    final grant = prior.grant?.matches(binding, feedback) == true
        ? prior.grant
        : null;
    final next = _LocalRecord(
      soundEnabled ?? prior.sound,
      hapticEnabled ?? prior.haptic,
      grant,
    );
    await _commit(next, current);
    return next.project(binding, feedback);
  }
}

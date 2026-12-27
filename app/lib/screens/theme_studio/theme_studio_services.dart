import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';

/// Only the three explicit palette variants; Monet is a source, not a mode.
enum StudioVariant {
  light,
  dark,
  amoled;

  Brightness get brightness =>
      this == light ? Brightness.light : Brightness.dark;
  bool get isAmoled => this == amoled;

  ThemeVariant of(ThemeProfile profile) => switch (this) {
    light => profile.light,
    dark => profile.dark,
    amoled => profile.amoled ?? profile.dark,
  };
}

/// UI-only reference to a specific immutable library revision. Local IDs
/// and workspace leases never enter the portable ThemeProfile.
@immutable
final class StudioProfileRef {
  const StudioProfileRef({
    required this.profileId,
    required this.revisionSha256,
  });

  final String profileId;
  final String revisionSha256;

  @override
  bool operator ==(Object other) =>
      other is StudioProfileRef &&
      other.profileId == profileId &&
      other.revisionSha256 == revisionSha256;

  @override
  int get hashCode => Object.hash(profileId, revisionSha256);
}

@immutable
final class StudioProfileSummary {
  const StudioProfileSummary({required this.ref, required this.name});

  final StudioProfileRef ref;
  final String name;
}

/// The backend supplies the opaque workspace lease. Every active-theme
/// mutation carries that exact lease and expected active revision. The UI
/// never substitutes the currently visible workspace after an await.
@immutable
final class StudioSession {
  const StudioSession({
    required this.lease,
    required this.activeRef,
    this.appliedRef,
  });

  final Object lease;

  /// Durable pointer, including a selection which could not be resolved.
  final StudioProfileRef? activeRef;

  /// A verified selection currently published on the actual app scene.
  final StudioProfileRef? appliedRef;
}

@immutable
final class StudioLibrary {
  StudioLibrary({
    required this.session,
    required List<StudioProfileSummary> profiles,
    this.activeProfile,
    this.recoveredIndex = false,
    this.activeUnavailable = false,
  }) : profiles = List.unmodifiable(profiles);

  final StudioSession session;
  final List<StudioProfileSummary> profiles;
  final ThemeProfile? activeProfile;
  final bool recoveredIndex;
  final bool activeUnavailable;
}

enum StudioMutationStatus {
  done,
  unchanged,
  workspaceChanged,
  completedWorkspaceChanged,
  uncertain,
  failed,
  clearedNotArchived,
}

@immutable
final class StudioMutation {
  const StudioMutation(this.status, {this.session});

  final StudioMutationStatus status;
  final StudioSession? session;

  bool get completed =>
      status == StudioMutationStatus.done ||
      status == StudioMutationStatus.unchanged;
}

/// Locally resolved theme data, using the same factory as the app. Optional
/// decoration is supplied only by the validated/cached image pipeline;
/// this view never decodes an untrusted manifest or a network image.
@immutable
final class StudioPreview {
  const StudioPreview({
    required this.theme,
    this.deviceFallback = false,
    this.valid = true,
    this.wallpaperSuppressed = false,
    this.cardOpacityLimited = false,
    this.decorate,
  });

  final ThemeData theme;
  final bool deviceFallback;
  final bool valid;
  final bool wallpaperSuppressed;
  final bool cardOpacityLimited;
  final Widget Function(Widget child)? decorate;
}

/// The importer returns a reviewed-in-the-editor candidate; selecting a file
/// never persists or applies it. Export is explicit and reports cancellation.
enum StudioExportTarget { saveFile, downloads, share }

enum StudioExportReceipt { saved, shareSelected, shareUnconfirmed, cancelled }

enum StudioDocumentFailure {
  unavailable,
  tooLarge,
  invalid,
  unsupportedPhoto,
  animatedPhoto,
  photoDimensions,
  photoEncoding,
  unsupportedSound,
  soundDuration,
  busy,
  failed,
}

final class StudioDocumentException implements Exception {
  const StudioDocumentException(this.failure);
  final StudioDocumentFailure failure;
}

abstract interface class StudioPortableActions {
  Future<ThemeProfile?> importProfile();
  Future<ThemeBackground?> pickBackground();
  Future<StudioExportReceipt> exportProfile(
    ThemeProfile profile,
    StudioExportTarget target,
  );
}

enum StudioCommunityFailure { network, tooLarge, invalidCatalog, integrity }

final class StudioCommunityException implements Exception {
  const StudioCommunityException(this.failure);
  final StudioCommunityFailure failure;
}

@immutable
final class StudioCommunityEntry {
  const StudioCommunityEntry({
    required this.handle,
    required this.id,
    required this.name,
    required this.author,
    required this.license,
    required this.profileVersion,
  });
  final Object handle;
  final String id;
  final String name;
  final String author;
  final String license;
  final int profileVersion;
}

@immutable
final class StudioCommunitySnapshot {
  StudioCommunitySnapshot({
    required this.handle,
    required this.revision,
    required this.schemaVersion,
    required this.isPreview,
    required List<StudioCommunityEntry> entries,
  }) : entries = List.unmodifiable(entries);

  final Object handle;
  final String revision;
  final int schemaVersion;
  final bool isPreview;
  final List<StudioCommunityEntry> entries;
}

/// No URL, file path or editable host passes the UI boundary. The exact
/// pinned snapshot/entry objects are returned to the catalog verifier.
abstract interface class StudioCommunityActions {
  Future<StudioCommunitySnapshot> browse();
  Future<ImageProvider> fetchPreview(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  );
  Future<ThemeProfile> fetchTheme(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  );
}

enum StudioFeedbackChannel {
  notRequested,
  off,
  played,
  blocked,
  unsupported,
  unready,
  busy,
  failed,
}

@immutable
final class StudioFeedbackAuditionResult {
  const StudioFeedbackAuditionResult({
    required this.sound,
    required this.haptic,
  });
  final StudioFeedbackChannel sound;
  final StudioFeedbackChannel haptic;
}

@immutable
final class StudioFeedbackLocalStatus {
  const StudioFeedbackLocalStatus({
    required this.soundEnabled,
    required this.hapticEnabled,
    required this.approved,
  });
  final bool soundEnabled;
  final bool hapticEnabled;
  final bool approved;
}

/// Opaque reviewed immutable active revision. Never includes a portable grant
/// of permission, system credentials, a raw lease token or a clip path in UI.
@immutable
final class StudioFeedbackReview {
  const StudioFeedbackReview({
    required this.handle,
    required this.profile,
    required this.session,
    required this.local,
  });
  final Object handle;
  final ThemeProfile profile;
  final StudioSession session;
  final StudioFeedbackLocalStatus local;
}

abstract interface class StudioFeedbackActions {
  Future<StudioFeedbackLocalStatus> loadLocalStatus();
  void beginPreview(Object token);
  void preparePreview(Object token, ThemeFeedback feedback);
  void cancelPreview(Object token);
  void endPreview(Object token);
  Future<ThemeFeedbackClip?> pickSound();
  Future<StudioFeedbackAuditionResult> audition(
    Object token,
    ThemeFeedbackCue cue,
    ThemeFeedback feedback,
  );
  Future<StudioFeedbackReview?> reviewActive(StudioSession session);
  Future<StudioSession> enableFeedback(StudioFeedbackReview review);
  Future<StudioSession> disableFeedback(StudioSession session);
  Future<StudioSession> setFeedbackMasters(
    StudioSession session, {
    bool? soundEnabled,
    bool? hapticEnabled,
  });
}

/// Narrow UI feature boundary. The production adapter coordinates the
/// immutable repository, generation-checked provider and portable codec.
/// Widget fixtures can exercise the complete user flow without mounting any
/// live VPN, subscription, network, storage or updater controller.
abstract interface class ThemeStudioServices {
  StudioPortableActions? get portable;
  StudioCommunityActions? get community;
  StudioFeedbackActions? get feedback;
  Future<StudioLibrary> loadLibrary();
  ThemeProfile createDraft({required bool fromCurrent, required String name});
  Future<ThemeProfile> loadProfile(StudioProfileRef ref);
  Future<StudioProfileRef> saveProfile(
    ThemeProfile profile, {
    StudioProfileRef? expected,
  });
  Future<StudioProfileRef> duplicateProfile(StudioProfileRef ref, String name);
  Future<StudioMutation> applyProfile(
    StudioProfileRef ref,
    StudioSession session,
  );
  Future<StudioMutation> clearProfile(StudioSession session);
  Future<StudioMutation> archiveProfile(
    StudioProfileRef ref,
    StudioSession session,
  );
  bool canSaveProfile(ThemeProfile profile);
  StudioPreview preview(ThemeProfile profile, StudioVariant variant);
}

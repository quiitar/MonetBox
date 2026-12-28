import 'dart:async';

import 'package:flutter/material.dart';

import '../../main.dart' show ThemeNotifier;
import '../../models/theme_profile.dart';
import '../../services/theme_studio/community_theme_catalog.dart';
import '../../services/theme_studio/portable_theme_codec.dart';
import '../../services/theme_studio/theme_file_io.dart';
import '../../services/theme_studio/theme_feedback_consent.dart';
import '../../services/theme_studio/theme_feedback_dispatcher.dart';
import '../../services/theme_studio/theme_local_sound_codec.dart';
import '../../services/theme_studio/theme_local_image_codec.dart';
import '../../services/theme_studio/theme_text.dart';
import '../../services/theme_studio/theme_workspace_selection_store.dart';
import '../../ui/theme/expressive_theme_extension.dart';
import '../../ui/theme/resolved_theme_appearance.dart';
import '../../ui/theme/theme_backdrop.dart';
import '../../ui/theme/theme_feedback_preview_scope.dart';
import '../../widgets/app_theme_seed.dart';
import '../../widgets/expressive/expressive_theme.dart';
import 'theme_studio_screen.dart';
import 'theme_studio_services.dart';

/// Owns the editor's bounded, in-memory preview cache, not the global provider
/// or any connection/update service.
class AppThemeStudioScreen extends StatefulWidget {
  const AppThemeStudioScreen({super.key, required this.notifier});
  final ThemeNotifier notifier;

  @override
  State<AppThemeStudioScreen> createState() => _AppThemeStudioScreenState();
}

class _AppThemeStudioScreenState extends State<AppThemeStudioScreen> {
  late final _services = AppThemeStudioServices(widget.notifier);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _services.previewService = ThemeFeedbackPreviewScope.of(context);
  }

  @override
  void dispose() {
    _services.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ThemeStudioScreen(services: _services, appAmoled: widget.notifier.amoled);
}

final class AppThemeStudioServices implements ThemeStudioServices {
  AppThemeStudioServices(this._notifier) {
    _notifier.addListener(_forgetResolved);
  }

  final ThemeNotifier _notifier;
  ThemeFeedbackPreviewService? previewService;
  late final _feedback = _AppStudioFeedbackActions(this);
  @override
  StudioFeedbackActions get feedback => _feedback;
  final _resolved =
      <ThemeProfile, Map<StudioVariant, ResolvedThemeAppearance?>>{};
  final _images = <ThemeBackground, Future<MemoryImage?>>{};

  @override
  final StudioPortableActions portable = const _LocalDocuments();

  @override
  final StudioCommunityActions community = _CommunityDocuments(
    CommunityThemeCatalog(),
  );

  void _forgetResolved() => _resolved.clear();

  void dispose() {
    _feedback.dispose();
    _notifier.removeListener(_forgetResolved);
    _resolved.clear();
    _images.clear();
  }

  static StudioProfileRef? _presentationRef(ThemeProfileRef? ref) => ref == null
      ? null
      : StudioProfileRef(
          profileId: ref.profileId,
          revisionSha256: ref.revisionSha256,
        );
  static ThemeProfileRef? _storedRef(StudioProfileRef? ref) =>
      ref == null ? null : ThemeProfileRef(ref.profileId, ref.revisionSha256);
  StudioSession _session(ThemeWorkspaceLease lease) => StudioSession(
    lease: lease,
    activeRef: _presentationRef(lease.selection.ref),
    appliedRef: _notifier.activeProfileRef == lease.selection.ref
        ? _presentationRef(lease.selection.ref)
        : null,
  );

  ThemeWorkspaceLease _checkSession(StudioSession session) {
    final lease = session.lease;
    if (lease is! ThemeWorkspaceLease ||
        _storedRef(session.activeRef) != lease.selection.ref ||
        !_notifier.isStudioLeaseCurrent(lease)) {
      throw const ThemeStorageException(ThemeStorageFailure.staleWorkspace);
    }
    return lease;
  }

  @override
  Future<StudioLibrary> loadLibrary() async {
    final lease = await _notifier.captureStudioLease();
    final index = await (await _notifier.themeProfileRepository).listProfiles();
    final confirm = await _notifier.captureStudioLease();
    if (!_notifier.isStudioLeaseCurrent(lease) ||
        !confirm.selection.sameSelection(lease.selection)) {
      throw const ThemeStorageException(ThemeStorageFailure.staleWorkspace);
    }
    final active = _notifier.activeProfileRef == confirm.selection.ref
        ? _notifier.activeProfile
        : null;
    return StudioLibrary(
      session: _session(confirm),
      profiles: [
        for (final item in index.profiles)
          StudioProfileSummary(
            ref: _presentationRef(item.ref)!,
            name: item.name,
          ),
      ],
      activeProfile: active,
      recoveredIndex: index.recoveredIndex,
      activeUnavailable:
          active == null &&
          confirm.selection.kind != ThemeWorkspaceSelectionKind.defaultTheme,
    );
  }

  @override
  ThemeProfile createDraft({required bool fromCurrent, required String name}) {
    if (fromCurrent) return _notifier.createStudioDraft(name);
    final variant = ThemeVariant(
      source: ThemeColorSource.seed,
      seed: kAppSeedColor.toARGB32() & 0xffffff,
    );
    return ThemeProfile(
      name: name,
      appearance: ThemeAppearance.legacy,
      light: variant,
      dark: variant,
    );
  }

  @override
  Future<ThemeProfile> loadProfile(StudioProfileRef ref) async =>
      (await (await _notifier.themeProfileRepository).loadRevision(
        _storedRef(ref)!,
      )).profile;

  @override
  Future<StudioProfileRef> saveProfile(
    ThemeProfile profile, {
    StudioProfileRef? expected,
  }) async {
    if (!canSaveProfile(profile)) {
      throw const ThemeStorageException(ThemeStorageFailure.invalidProfile);
    }
    final repository = await _notifier.themeProfileRepository;
    return _presentationRef(
      expected == null
          ? await repository.saveNew(profile)
          : await repository.saveRevision(_storedRef(expected)!, profile),
    )!;
  }

  @override
  Future<StudioProfileRef> duplicateProfile(
    StudioProfileRef ref,
    String name,
  ) async => _presentationRef(
    await (await _notifier.themeProfileRepository).duplicate(
      _storedRef(ref)!,
      name: name,
    ),
  )!;

  static StudioMutationStatus _failure(ThemeStorageException error) =>
      switch (error.failure) {
        ThemeStorageFailure.staleWorkspace ||
        ThemeStorageFailure.selectionChanged =>
          StudioMutationStatus.workspaceChanged,
        ThemeStorageFailure.commitUncertain => StudioMutationStatus.uncertain,
        _ => StudioMutationStatus.failed,
      };

  Future<StudioMutation> _recheckResult(
    ThemeWorkspaceLease previous,
    ThemeProfileRef? intended,
    StudioMutationStatus status,
  ) async {
    try {
      final current = await _notifier.captureStudioLease();
      if (!_notifier.isStudioLeaseCurrent(previous)) {
        return StudioMutation(
          status == StudioMutationStatus.done
              ? StudioMutationStatus.completedWorkspaceChanged
              : StudioMutationStatus.workspaceChanged,
        );
      }
      if (current.selection.ref != intended) {
        return const StudioMutation(StudioMutationStatus.workspaceChanged);
      }
      return StudioMutation(status, session: _session(current));
    } catch (_) {
      // The durable result is known, but never issue a lease for an unseen scene.
      return StudioMutation(
        status == StudioMutationStatus.done
            ? StudioMutationStatus.completedWorkspaceChanged
            : StudioMutationStatus.workspaceChanged,
      );
    }
  }

  Future<StudioMutation> _select(
    StudioSession session,
    ThemeProfileRef? ref,
  ) async {
    try {
      final lease = _checkSession(session);
      final result = ref == null
          ? await _notifier.clearProfile(lease, lease.selection.ref)
          : await _notifier.applyProfile(ref, lease, lease.selection.ref);
      if (result == ThemeWorkspaceCommit.committedWorkspaceChanged) {
        return const StudioMutation(
          StudioMutationStatus.completedWorkspaceChanged,
        );
      }
      final selectionBecameVisible =
          ref != null &&
          _notifier.activeProfileRef == ref &&
          _storedRef(session.appliedRef) != ref;
      return await _recheckResult(
        lease,
        ref,
        result == ThemeWorkspaceCommit.committed || selectionBecameVisible
            ? StudioMutationStatus.done
            : StudioMutationStatus.unchanged,
      );
    } on ThemeStorageException catch (error) {
      final status = _failure(error);
      return StudioMutation(
        status,
        session: status == StudioMutationStatus.failed ? session : null,
      );
    }
  }

  @override
  Future<StudioMutation> applyProfile(
    StudioProfileRef ref,
    StudioSession session,
  ) => _select(session, _storedRef(ref)!);

  @override
  Future<StudioMutation> clearProfile(StudioSession session) =>
      _select(session, null);

  @override
  Future<StudioMutation> archiveProfile(
    StudioProfileRef ref,
    StudioSession session,
  ) async {
    try {
      final lease = _checkSession(session);
      final result = await _notifier.archiveProfile(
        _storedRef(ref)!,
        lease,
        lease.selection.ref,
      );
      if (result.archived || result.clearedSelection) {
        return await _recheckResult(
          lease,
          result.clearedSelection ? null : lease.selection.ref,
          result.archived
              ? StudioMutationStatus.done
              : StudioMutationStatus.clearedNotArchived,
        );
      }
      return const StudioMutation(StudioMutationStatus.failed);
    } on ThemeStorageException catch (error) {
      return StudioMutation(_failure(error));
    }
  }

  ResolvedThemeAppearance? _resolve(
    ThemeProfile profile,
    StudioVariant variant,
  ) {
    final values = _resolved.putIfAbsent(profile, () => {});
    if (_resolved.length > 4) _resolved.remove(_resolved.keys.first);
    return values.putIfAbsent(variant, () {
      try {
        return _notifier.resolveStudioPreview(
          profile,
          variant.brightness,
          amoled: variant.isAmoled,
        );
      } on ThemeProfileFormatException {
        return null;
      }
    });
  }

  @override
  bool canSaveProfile(ThemeProfile profile) {
    try {
      validateThemeName(profile.name);
      return StudioVariant.values.every(
        (variant) => _resolve(profile, variant) != null,
      );
    } catch (_) {
      return false;
    }
  }

  Future<MemoryImage?> _verifiedImage(ThemeBackground descriptor) async {
    try {
      return MemoryImage(
        await PortableThemeCodec.verifiedBackgroundBytes(descriptor),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  StudioPreview preview(ThemeProfile profile, StudioVariant variant) {
    final resolved = _resolve(profile, variant);
    final descriptor = resolved?.background;
    final theme = expressiveTheme(
      brightness: variant.brightness,
      amoled: variant.isAmoled,
      resolved: resolved,
    );
    final tokens = theme.extension<ExpressiveThemeExtension>();
    final wantedWallpaper =
        descriptor != null && (tokens?.requestedBackdropOpacity ?? 0) > 0;
    final safeWallpaper =
        wantedWallpaper && tokens!.safeBackdropOpacity(theme.colorScheme) > 0;
    return StudioPreview(
      theme: theme,
      wallpaperSuppressed: wantedWallpaper && !safeWallpaper,
      cardOpacityLimited: resolved?.composition.cardOpacityLimited ?? false,
      valid: resolved != null,
      deviceFallback: resolved?.devicePaletteUnavailable ?? false,
      decorate: !safeWallpaper
          ? null
          : (child) {
              // Swatches and contrast checks resolve colors repeatedly and
              // never access image bytes. Only a mounted live specimen does.
              final image = _images.putIfAbsent(
                descriptor,
                () => _verifiedImage(descriptor),
              );
              if (_images.length > 4) _images.remove(_images.keys.first);
              return FutureBuilder<MemoryImage?>(
                // A new descriptor cannot show the old photo during a wait.
                key: ValueKey(descriptor.sha256),
                future: image,
                builder: (_, state) =>
                    ThemeBackgroundSurface(image: state.data, child: child),
              );
            },
    );
  }
}

final class _AppStudioFeedbackActions implements StudioFeedbackActions {
  _AppStudioFeedbackActions(this.owner);
  final AppThemeStudioServices owner;
  Object? _previewToken;
  Map<String, ThemeFeedbackClip>? _preparedClips;
  ThemeNotifier get _notifier => owner._notifier;

  StudioFeedbackLocalStatus get _local {
    final state = _notifier.feedbackState;
    return StudioFeedbackLocalStatus(
      soundEnabled: state.soundEnabled,
      hapticEnabled: state.hapticEnabled,
      approved: state.approved,
    );
  }

  @override
  Future<StudioFeedbackLocalStatus> loadLocalStatus() async => _local;

  @override
  void beginPreview(Object token) {
    if (!identical(_previewToken, token)) {
      owner.previewService?.stop();
      _previewToken = token;
      _preparedClips = null;
    }
  }

  @override
  void preparePreview(Object token, ThemeFeedback feedback) {
    if (!identical(token, _previewToken)) return;
    final service = owner.previewService;
    if (service != null) {
      final prepared = _preparedClips;
      if (prepared != null &&
          prepared.length == feedback.clips.length &&
          prepared.entries.every((e) => feedback.clips[e.key] == e.value)) {
        return;
      }
      _preparedClips = feedback.clips;
      // Warming a verified bounded sample bank is not a request to play.
      unawaited(
        service.prepare(clips: feedback.clips).catchError((Object _) {
          _preparedClips = null;
        }),
      );
    }
  }

  @override
  void cancelPreview(Object token) {
    if (!identical(token, _previewToken)) return;
    owner.previewService?.stop();
    _preparedClips = null;
  }

  @override
  void endPreview(Object token) {
    if (!identical(token, _previewToken)) return;
    owner.previewService?.stop();
    _previewToken = null;
  }

  void dispose() {
    if (_previewToken != null) owner.previewService?.stop();
    _previewToken = null;
  }

  static StudioFeedbackChannel _channel(ThemeFeedbackChannelResult result) =>
      switch (result) {
        ThemeFeedbackChannelResult.notRequested =>
          StudioFeedbackChannel.notRequested,
        ThemeFeedbackChannelResult.played => StudioFeedbackChannel.played,
        ThemeFeedbackChannelResult.blocked => StudioFeedbackChannel.blocked,
        ThemeFeedbackChannelResult.unsupported =>
          StudioFeedbackChannel.unsupported,
        ThemeFeedbackChannelResult.unready => StudioFeedbackChannel.unready,
        ThemeFeedbackChannelResult.busy => StudioFeedbackChannel.busy,
        ThemeFeedbackChannelResult.failed => StudioFeedbackChannel.failed,
      };

  @override
  Future<StudioFeedbackAuditionResult> audition(
    Object token,
    ThemeFeedbackCue cue,
    ThemeFeedback feedback,
  ) async {
    final service = owner.previewService;
    StudioFeedbackAuditionResult unavailable(
      StudioFeedbackChannel failure,
    ) => StudioFeedbackAuditionResult(
      sound: cue.sound == null ? StudioFeedbackChannel.notRequested : failure,
      haptic: cue.haptic == null ? StudioFeedbackChannel.notRequested : failure,
    );
    if (!identical(token, _previewToken)) {
      return unavailable(StudioFeedbackChannel.blocked);
    }
    if (service == null) return unavailable(StudioFeedbackChannel.unsupported);
    final output = await service.audition(cue: cue, clips: feedback.clips);
    if (!identical(token, _previewToken)) {
      return unavailable(StudioFeedbackChannel.blocked);
    }
    if (output.status != ThemeFeedbackDispatchStatus.accepted) {
      return unavailable(StudioFeedbackChannel.blocked);
    }
    return StudioFeedbackAuditionResult(
      sound:
          cue.sound?.mode == ThemeFeedbackSoundMode.off ||
              cue.sound?.volumePermille == 0
          ? StudioFeedbackChannel.off
          : _channel(output.output.sound),
      haptic: cue.haptic?.mode == ThemeFeedbackHapticMode.off
          ? StudioFeedbackChannel.off
          : _channel(output.output.haptic),
    );
  }

  @override
  Future<ThemeFeedbackClip?> pickSound() async {
    final picked = await ThemeFileIO.pickSound();
    if (picked is ThemePickCancelled) return null;
    if (picked is! ThemePicked) {
      throw StudioDocumentException(_LocalDocuments._pickFailure(picked));
    }
    try {
      return await PortableThemeCodec.normalizeSound(picked.bytes);
    } on ThemeLocalSoundException catch (error) {
      throw StudioDocumentException(switch (error.code) {
        ThemeLocalSoundCode.tooLarge => StudioDocumentFailure.tooLarge,
        ThemeLocalSoundCode.unsupported =>
          StudioDocumentFailure.unsupportedSound,
        ThemeLocalSoundCode.duration => StudioDocumentFailure.soundDuration,
        ThemeLocalSoundCode.invalid => StudioDocumentFailure.invalid,
      });
    }
  }

  Future<ThemeWorkspaceLease> _verifiedCurrent(StudioSession session) async {
    final original = owner._checkSession(session);
    final current = await _notifier.captureStudioLease();
    if (!_notifier.isStudioLeaseCurrent(original) ||
        !original.selection.sameSelection(current.selection)) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    return current;
  }

  @override
  Future<StudioFeedbackReview?> reviewActive(StudioSession session) async {
    final lease = await _verifiedCurrent(session);
    final ref = lease.selection.ref;
    final profile = _notifier.activeProfile;
    if (ref == null ||
        profile == null ||
        profile.feedback.isEmpty ||
        _notifier.activeProfileRef != ref) {
      return null;
    }
    return StudioFeedbackReview(
      handle: (
        lease: lease,
        ref: ref,
        digest: themeFeedbackDigest(profile.feedback),
      ),
      profile: profile,
      session: owner._session(lease),
      local: _local,
    );
  }

  Future<StudioSession> _sameScopeAfter(ThemeWorkspaceLease lease) async {
    final next = await _notifier.captureStudioLease();
    if (!_notifier.isStudioLeaseCurrent(lease) ||
        next.selection.ref != lease.selection.ref) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    return owner._session(next);
  }

  @override
  Future<StudioSession> enableFeedback(StudioFeedbackReview review) async {
    final handle = review.handle;
    if (handle
        is! ({ThemeWorkspaceLease lease, ThemeProfileRef ref, String digest})) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    final current = await _verifiedCurrent(review.session);
    if (!current.selection.sameSelection(handle.lease.selection) ||
        !_notifier.isStudioLeaseCurrent(handle.lease) ||
        handle.digest != themeFeedbackDigest(review.profile.feedback)) {
      throw const ThemeStorageException(ThemeStorageFailure.selectionChanged);
    }
    await _notifier.enableStudioFeedback(
      handle.lease,
      handle.ref,
      handle.digest,
    );
    return _sameScopeAfter(handle.lease);
  }

  @override
  Future<StudioSession> disableFeedback(StudioSession session) async {
    final lease = await _verifiedCurrent(session);
    await _notifier.disableStudioFeedback(lease);
    return _sameScopeAfter(lease);
  }

  @override
  Future<StudioSession> setFeedbackMasters(
    StudioSession session, {
    bool? soundEnabled,
    bool? hapticEnabled,
  }) async {
    final lease = await _verifiedCurrent(session);
    await _notifier.setStudioFeedbackMasters(
      lease,
      soundEnabled: soundEnabled,
      hapticEnabled: hapticEnabled,
    );
    return _sameScopeAfter(lease);
  }
}

final class _LocalDocuments implements StudioPortableActions {
  const _LocalDocuments();

  static StudioDocumentFailure _pickFailure(ThemePickOutcome outcome) =>
      switch (outcome) {
        ThemePickUnavailable() => StudioDocumentFailure.unavailable,
        ThemePickTooLarge() => StudioDocumentFailure.tooLarge,
        ThemePickFailed(busy: true) => StudioDocumentFailure.busy,
        _ => StudioDocumentFailure.failed,
      };

  @override
  Future<ThemeProfile?> importProfile() async {
    final result = await ThemeFileIO.pick();
    if (result is ThemePickCancelled) return null;
    if (result is! ThemePicked) {
      throw StudioDocumentException(_pickFailure(result));
    }
    try {
      return await PortableThemeCodec.decode(result.bytes);
    } on ThemeFormatException catch (error) {
      throw StudioDocumentException(
        error.code == ThemeFormatCode.tooLarge
            ? StudioDocumentFailure.tooLarge
            : StudioDocumentFailure.invalid,
      );
    }
  }

  @override
  Future<ThemeBackground?> pickBackground() async {
    final result = await ThemeFileIO.pickBackground();
    if (result is ThemePickCancelled) return null;
    if (result is! ThemePicked) {
      throw StudioDocumentException(_pickFailure(result));
    }
    try {
      return await ThemeLocalImageCodec.normalizeBackground(result.bytes);
    } on ThemeLocalImageException catch (error) {
      throw StudioDocumentException(switch (error.code) {
        ThemeLocalImageCode.tooLarge => StudioDocumentFailure.tooLarge,
        ThemeLocalImageCode.unsupported =>
          StudioDocumentFailure.unsupportedPhoto,
        ThemeLocalImageCode.animated => StudioDocumentFailure.animatedPhoto,
        ThemeLocalImageCode.dimensions => StudioDocumentFailure.photoDimensions,
        ThemeLocalImageCode.encoding => StudioDocumentFailure.photoEncoding,
        ThemeLocalImageCode.invalid => StudioDocumentFailure.invalid,
      });
    }
  }

  @override
  Future<StudioExportReceipt> exportProfile(
    ThemeProfile profile,
    StudioExportTarget target,
  ) async {
    final result = await ThemeFileIO.export(profile, switch (target) {
      StudioExportTarget.saveFile => ThemeExportTarget.saveFile,
      StudioExportTarget.downloads => ThemeExportTarget.downloads,
      StudioExportTarget.share => ThemeExportTarget.share,
    });
    return switch (result) {
      ThemeExportSaved() => StudioExportReceipt.saved,
      ThemeExportShared() => StudioExportReceipt.shareSelected,
      ThemeExportUnconfirmed() => StudioExportReceipt.shareUnconfirmed,
      ThemeExportCancelled() => StudioExportReceipt.cancelled,
      ThemeExportUnavailable() => throw const StudioDocumentException(
        StudioDocumentFailure.unavailable,
      ),
      ThemeExportInvalid() => throw const StudioDocumentException(
        StudioDocumentFailure.invalid,
      ),
      ThemeExportFailed() => throw const StudioDocumentException(
        StudioDocumentFailure.failed,
      ),
    };
  }
}

final class _CommunityDocuments implements StudioCommunityActions {
  const _CommunityDocuments(this._catalog);
  final CommunityThemeCatalog _catalog;

  static Future<T> _verified<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on CommunityThemeException catch (error) {
      throw StudioCommunityException(
        StudioCommunityFailure.values.byName(error.code.name),
      );
    }
  }

  @override
  Future<StudioCommunitySnapshot> browse() => _verified(() async {
    final snapshot = await _catalog.browse();
    return StudioCommunitySnapshot(
      handle: snapshot,
      revision: snapshot.revision,
      schemaVersion: snapshot.schemaVersion,
      isPreview: snapshot.isPreview,
      entries: [
        for (final entry in snapshot.entries)
          StudioCommunityEntry(
            handle: entry,
            id: entry.id,
            name: entry.name,
            author: entry.author,
            license: entry.license,
            profileVersion: entry.themeSchemaVersion,
          ),
      ],
    );
  });

  @override
  Future<ThemeProfile> fetchTheme(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  ) => _verified(
    () => _catalog.fetchTheme(
      snapshot.handle as CommunityThemeSnapshot,
      entry.handle as CommunityThemeEntry,
    ),
  );

  @override
  Future<ImageProvider> fetchPreview(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  ) => _verified(
    () async => MemoryImage(
      await _catalog.fetchPreview(
        snapshot.handle as CommunityThemeSnapshot,
        entry.handle as CommunityThemeEntry,
      ),
    ),
  );
}

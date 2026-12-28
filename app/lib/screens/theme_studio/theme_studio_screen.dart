import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../ui/app_brand.dart';
import '../../widgets/blocks.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import '../../widgets/safe_bottom.dart';
import 'theme_studio_community.dart';
import 'theme_feedback_review_screen.dart';
import 'theme_studio_editor.dart';
import 'theme_studio_services.dart';
import 'theme_studio_feedback_binding.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import 'theme_studio_documents.dart';

enum _LibraryAction { apply, rename, duplicate, export, archive }

/// The library is deliberately separate from the ordinary Appearance page.
/// It reads only lightweight local summaries, loads one selected profile,
/// and never starts a network request simply because it was opened.
class ThemeStudioScreen extends StatefulWidget {
  const ThemeStudioScreen({super.key, required this.services, this.appAmoled});
  final ThemeStudioServices services;
  final bool? appAmoled;

  @override
  State<ThemeStudioScreen> createState() => _ThemeStudioScreenState();
}

class _ThemeStudioScreenState extends State<ThemeStudioScreen> {
  StudioLibrary? _library;
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;
  bool _stale = false;
  String? _notice;
  bool _noticeFailure = false;
  final _libraryScroll = ScrollController();

  ThemeStudioServices get _service => widget.services;
  // A retained library is a useful recovery view, but a failed refresh may
  // have left stale profile refs or a stale workspace lease.
  bool get _blocked => _busy || _loading || _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_load(initial: true));
  }

  @override
  void dispose() {
    _libraryScroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    if (!initial && mounted) setState(() => _loading = true);
    try {
      final library = await _service.loadLibrary();
      if (!mounted) return;
      setState(() {
        _library = library;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _failed = true);
        // Return the reader to the recovery banner after a failed refresh,
        // even if they had opened a theme deep in a long library.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _failed && _libraryScroll.hasClients) {
            _libraryScroll.jumpTo(0);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _report(String message, {bool failure = false}) {
    if (mounted) {
      setState(() {
        _notice = message;
        _noticeFailure = failure;
      });
    }
  }

  Future<void> _operation(Future<void> Function() action) async {
    if (_blocked) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await action();
    } on StudioDocumentException catch (error) {
      _report(studioDocumentMessage(error), failure: true);
    } catch (_) {
      _report(
        getLocalText.s('Something went wrong. Please try again.'),
        failure: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor(
    ThemeProfile profile, {
    StudioProfileRef? ref,
  }) async {
    final library = _library;
    if (!mounted || library == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ThemeStudioEditorScreen(
          services: _service,
          initial: profile,
          ref: ref,
          session: library.session,
          appAmoled: widget.appAmoled,
        ),
      ),
    );
    if (mounted) await _load();
  }

  StudioProfileRef? _editableCurrentRef(StudioLibrary library) {
    final applied = library.session.appliedRef;
    return applied != null &&
            library.activeProfile != null &&
            library.profiles.any((item) => item.ref == applied)
        ? applied
        : null;
  }

  /// A saved current revision can be edited directly. The applied copy can
  /// instead be older than the library's latest revision (or archived in a
  /// different workspace); don't edit that revision in place or overwrite the
  /// newer saved one.
  Future<void> _customizeCurrent() => _operation(() async {
    final library = _library;
    if (library == null || _stale) return;
    final ref = _editableCurrentRef(library);
    if (ref != null) {
      final profile = await _service.loadProfile(ref);
      if (mounted) await _openEditor(profile, ref: ref);
      return;
    }
    final current = library.activeProfile;
    final name = current == null
        ? getLocalText.s('New theme')
        : '${String.fromCharCodes(current.name.runes.take(48))} · ${getLocalText.s('Copy')}';
    await _openEditor(
      current?.copyWith(name: name) ??
          _service.createDraft(fromCurrent: true, name: name),
    );
  });

  Future<void> _create() => _operation(() async {
    final current = await showExpressiveBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            // bottom-inset: handled — shared modal supplies SafeArea.
            16,
            8,
            16,
            16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                getLocalText.s('Create theme'),
                style: Theme.of(ctx).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              ExpressivePressable(
                key: const ValueKey('studio-create-current'),
                color: Theme.of(ctx).colorScheme.primaryContainer,
                padding: const EdgeInsets.all(16),
                onTap: () => Navigator.pop(ctx, true),
                child: Row(
                  children: [
                    const Icon(Icons.palette_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(getLocalText.s('From current appearance')),
                          const SizedBox(height: 4),
                          Text(
                            getLocalText.s(
                              'Keep the appearance you already use.',
                            ),
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ExpressivePressable(
                key: const ValueKey('studio-create-default'),
                color: Theme.of(ctx).colorScheme.surfaceContainerHigh,
                padding: const EdgeInsets.all(16),
                onTap: () => Navigator.pop(ctx, false),
                child: Row(
                  children: [
                    const Icon(Icons.restart_alt_rounded),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(getLocalText.s('From standard appearance')),
                          const SizedBox(height: 4),
                          Text(
                            getLocalText.s(
                              'Start from the original MonetBox design.',
                            ),
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (current == null || !mounted) return;
    await _openEditor(
      _service.createDraft(
        fromCurrent: current,
        name: getLocalText.s('New theme'),
      ),
    );
  });

  Future<void> _import() => _operation(() async {
    final portable = _service.portable;
    if (portable == null) return;
    final candidate = await portable.importProfile();
    if (candidate != null && mounted) {
      // The editor is the review surface. No profile save or apply occurred
      // merely by choosing a local package.
      await _openEditor(candidate);
    }
  });

  Future<void> _reviewFeedback() => _operation(() async {
    final actions = _service.feedback;
    final library = _library;
    if (actions == null || library == null) return;
    await Navigator.of(context).push<StudioSession>(
      MaterialPageRoute(
        builder: (_) => ThemeFeedbackReviewScreen(
          actions: actions,
          session: library.session,
        ),
      ),
    );
    if (mounted) await _load();
  });

  Future<void> _community() => _operation(() async {
    final catalog = _service.community;
    if (catalog == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StudioCommunityScreen(
          catalog: catalog,
          onTryTheme: (profile, stillCurrent) async {
            // A previous editor may have failed to refresh the library.
            // Retain catalog context without handing stale leases to a draft.
            if (!stillCurrent()) return;
            if (_failed) await _load();
            if (!stillCurrent()) return;
            if (!mounted || _failed || _stale) {
              throw StateError('Studio library is not available');
            }
            await _openEditor(profile);
          },
        ),
      ),
    );
  });

  Future<void> _mutate(
    Future<StudioMutation> Function(StudioSession session) action, {
    String? success,
  }) async {
    final session = _library?.session;
    if (session == null || _stale) return;
    final result = await action(session);
    if (!mounted) return;
    if (result.status == StudioMutationStatus.workspaceChanged ||
        result.status == StudioMutationStatus.completedWorkspaceChanged ||
        result.status == StudioMutationStatus.uncertain) {
      _stale = true;
    }
    if (result.completed ||
        result.status == StudioMutationStatus.clearedNotArchived) {
      await _load();
    }
    _report(
      result.completed && success != null
          ? success
          : studioMutationMessage(result.status),
      failure: !result.completed,
    );
  }

  Future<void> _apply(StudioProfileRef ref) =>
      _mutate((session) => _service.applyProfile(ref, session));

  Future<void> _default() => _operation(
    () => _mutate(
      _service.clearProfile,
      success: getLocalText.s('Default appearance restored.'),
    ),
  );

  Future<void> _archive(StudioProfileSummary item) async {
    if (_stale || !mounted) return;
    final active = _library?.session.activeRef?.profileId == item.ref.profileId;
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(getLocalText.s('Remove theme?')),
        content: Text(
          active
              ? getLocalText.s(
                  'The default appearance returns in this workspace. Other workspaces keep their applied copy.',
                )
              : getLocalText.s('Remove this saved theme from your library?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(getLocalText.s('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(getLocalText.s('Remove')),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    await _mutate(
      (session) => _service.archiveProfile(item.ref, session),
      success: getLocalText.s('Theme removed.'),
    );
  }

  Future<void> _act(
    StudioProfileSummary item,
    _LibraryAction action,
  ) => _operation(() async {
    if (action == _LibraryAction.archive) {
      await _archive(item);
      return;
    }
    if (action == _LibraryAction.apply) {
      await _apply(item.ref);
      return;
    }
    final profile = await _service.loadProfile(item.ref);
    if (!mounted) return;
    switch (action) {
      case _LibraryAction.rename:
        final name = await showStudioNameDialog(context, profile);
        if (name == null || !mounted) return;
        await _service.saveProfile(
          profile.copyWith(name: name),
          expected: item.ref,
        );
        if (mounted) {
          await _load();
          _report(getLocalText.s('Theme saved. Apply it when ready.'));
        }
      case _LibraryAction.duplicate:
        final name = await showStudioNameDialog(
          context,
          profile,
          initial:
              '${String.fromCharCodes(profile.name.runes.take(48))} · ${getLocalText.s('Copy')}',
        );
        if (name == null || !mounted) return;
        await _service.duplicateProfile(item.ref, name);
        if (mounted) {
          await _load();
          _report(getLocalText.s('Theme saved. Apply it when ready.'));
        }
      case _LibraryAction.export:
        final portable = _service.portable;
        if (portable != null) {
          final receipt = await exportStudioProfile(context, portable, profile);
          if (receipt != null) _report(studioExportMessage(receipt));
        }
      case _LibraryAction.apply:
      case _LibraryAction.archive:
        break;
    }
  });

  Widget _activeCard(BuildContext context, StudioLibrary library) {
    final active = library.activeProfile != null;
    final profile =
        library.activeProfile ??
        _service.createDraft(fromCurrent: true, name: kAppName);
    final light = _service
        .preview(profile, StudioVariant.light)
        .theme
        .colorScheme;
    final dark = _service
        .preview(profile, StudioVariant.dark)
        .theme
        .colorScheme;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_outline, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    getLocalText.s('Current theme'),
                    style: text.titleSmall?.copyWith(color: cs.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(active ? profile.name : kAppName, style: text.headlineSmall),
            Text(
              active
                  ? getLocalText.s('Applied in this workspace')
                  : getLocalText.s('Standard appearance'),
              style: text.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _PaletteCard(
                    colors: light,
                    name: getLocalText.s('Light'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _PaletteCard(
                    colors: dark,
                    name: getLocalText.s('Dark'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('studio-customize-current'),
              style: studioMaterialTapStyle(context),
              onPressed: _blocked || _stale
                  ? null
                  : studioAccepted(
                      context,
                      _editableCurrentRef(library) != null
                          ? ThemeFeedbackAction.studioSelectTheme
                          : ThemeFeedbackAction.studioCreate,
                      _customizeCurrent,
                    ),
              child: Text(
                _editableCurrentRef(library) != null
                    ? getLocalText.s('Edit theme')
                    : active
                    ? getLocalText.s('Customize a copy')
                    : getLocalText.s('Customize appearance'),
                textAlign: TextAlign.center,
              ),
            ),
            if (library.activeUnavailable)
              Text(
                getLocalText.s(
                  'The selected theme is unavailable. Standard appearance is shown.',
                ),
              ),
            if (active || library.activeUnavailable) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('studio-default'),
                style: studioMaterialTapStyle(context),
                onPressed: _blocked || _stale
                    ? null
                    : studioAccepted(
                        context,
                        ThemeFeedbackAction.studioReset,
                        _default,
                      ),
                child: Text(getLocalText.s('Use default appearance')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Lead with the selected theme without disturbing the rest of the
  /// repository's ordering or claiming an unavailable revision is applied.
  Iterable<StudioProfileSummary> _orderedProfiles(StudioLibrary library) sync* {
    final selected = library.session.activeRef?.profileId;
    for (final item in library.profiles) {
      if (item.ref.profileId == selected) yield item;
    }
    for (final item in library.profiles) {
      if (item.ref.profileId != selected) yield item;
    }
  }

  Widget _profileTile(
    BuildContext context,
    StudioLibrary library,
    StudioProfileSummary item,
  ) {
    final applied = library.session.appliedRef == item.ref;
    final olderApplied =
        library.session.appliedRef?.profileId == item.ref.profileId && !applied;
    final selectedUnavailable =
        library.activeUnavailable &&
        library.session.activeRef?.profileId == item.ref.profileId;
    final canRetrySelected =
        selectedUnavailable && library.session.activeRef == item.ref;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: applied ? scheme.secondaryContainer : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: ExpressivePressable(
                    key: ValueKey('studio-profile-${item.ref.profileId}'),
                    feedbackAction: ThemeFeedbackAction.studioSelectTheme,
                    borderRadius: BorderRadius.circular(24),
                    padding: const EdgeInsets.all(14),
                    onTap: _blocked
                        ? null
                        : () => unawaited(
                            _operation(() async {
                              final profile = await _service.loadProfile(
                                item.ref,
                              );
                              if (mounted) {
                                await _openEditor(profile, ref: item.ref);
                              }
                            }),
                          ),
                    child: Row(
                      children: [
                        Icon(
                          applied
                              ? Icons.check_circle_outline
                              : Icons.palette_outlined,
                          color: applied
                              ? scheme.onSecondaryContainer
                              : scheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: applied
                                          ? scheme.onSecondaryContainer
                                          : scheme.onSurface,
                                    ),
                              ),
                              Text(
                                applied
                                    ? getLocalText.s('Applied')
                                    : olderApplied
                                    ? getLocalText.s('Older revision applied')
                                    : selectedUnavailable
                                    ? getLocalText.s(
                                        'Selected revision unavailable',
                                      )
                                    : getLocalText.s('Saved, not applied'),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: applied
                                          ? scheme.onSecondaryContainer
                                          : scheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: applied
                                        ? scheme.onSecondaryContainer
                                        : scheme.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      getLocalText.s('Edit'),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: applied
                                                ? scheme.onSecondaryContainer
                                                : scheme.primary,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ExpressiveIconButton(
                  key: ValueKey('studio-profile-menu-${item.ref.profileId}'),
                  tooltip: getLocalText.s('More options'),
                  icon: const Icon(Icons.more_vert),
                  feedbackAction: ThemeFeedbackAction.commonMenu,
                  onPressed: _blocked
                      ? null
                      : () async {
                          final action =
                              await studioActionMenu<_LibraryAction>(context, [
                                StudioMenuEntry(
                                  value: _LibraryAction.apply,
                                  enabled: !applied && !_stale,
                                  label: canRetrySelected
                                      ? getLocalText.s('Retry applying')
                                      : getLocalText.s('Apply'),
                                  action: ThemeFeedbackAction.studioApply,
                                ),
                                StudioMenuEntry(
                                  value: _LibraryAction.rename,
                                  label: getLocalText.s('Rename'),
                                  action: ThemeFeedbackAction.studioEditField,
                                ),
                                StudioMenuEntry(
                                  value: _LibraryAction.duplicate,
                                  label: getLocalText.s('Duplicate'),
                                  action: ThemeFeedbackAction.studioCreate,
                                ),
                                if (_service.portable != null)
                                  StudioMenuEntry(
                                    value: _LibraryAction.export,
                                    label: getLocalText.s('Export'),
                                    action: ThemeFeedbackAction.studioExport,
                                  ),
                                StudioMenuEntry(
                                  value: _LibraryAction.archive,
                                  enabled: !_stale,
                                  label: getLocalText.s('Remove'),
                                  action: ThemeFeedbackAction.studioReset,
                                ),
                              ]);
                          if (action != null && mounted) {
                            await _act(item, action);
                          }
                        },
                ),
                const SizedBox(width: 4),
              ],
            ),
            if (!applied)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: FilledButton.tonal(
                  key: ValueKey('studio-profile-apply-${item.ref.profileId}'),
                  style: studioMaterialTapStyle(context),
                  onPressed: _blocked || _stale
                      ? null
                      : studioAccepted(
                          context,
                          ThemeFeedbackAction.studioApply,
                          () => unawaited(_operation(() => _apply(item.ref))),
                        ),
                  child: Text(
                    getLocalText.s('Apply theme'),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _refreshError(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: const ValueKey('studio-library-refresh-error'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  getLocalText.s(
                    'Could not refresh your themes. Showing the last loaded library.',
                  ),
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const ValueKey('studio-library-retry'),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onErrorContainer,
                ),
                onPressed: _busy || _loading ? null : _load,
                child: Text(getLocalText.s('Retry')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    return ThemeFeedbackRoleScope(
      group: ThemeFeedbackGroup.studio,
      child: Scaffold(
        key: const ValueKey('studio-library'),
        appBar: ExpressiveTopBar(
          title: Text(getLocalText.s('Theme Studio')),
          actions: [
            if (_service.portable != null)
              ExpressiveIconButton(
                key: const ValueKey('studio-import'),
                feedbackAction: ThemeFeedbackAction.studioImport,
                tooltip: getLocalText.s('Import'),
                icon: const Icon(Icons.upload_file_outlined),
                onPressed: _blocked ? null : _import,
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, box) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  controller: _libraryScroll,
                  padding: const EdgeInsets.fromLTRB(
                    // bottom-inset: handled — body SafeArea consumes the inset.
                    16,
                    8,
                    16,
                    24,
                  ).withSafeBottom(context),
                  children: [
                    if (library == null && _loading)
                      Text(getLocalText.s('Loading…'))
                    else if (_failed && library == null) ...[
                      Text(getLocalText.s('Could not open your themes.')),
                      TextButton(
                        onPressed: _busy ? null : _load,
                        child: Text(getLocalText.s('Retry')),
                      ),
                    ] else if (library != null) ...[
                      if (_failed) _refreshError(context),
                      if (_notice != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _notice!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: _noticeFailure
                                        ? Theme.of(context).colorScheme.error
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      if (library.recoveredIndex)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            getLocalText.s(
                              'The theme library was recovered. Review your saved themes.',
                            ),
                          ),
                        ),
                      _activeCard(context, library),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('studio-create'),
                            style: studioMaterialTapStyle(context),
                            onPressed: _blocked
                                ? null
                                : studioAccepted(
                                    context,
                                    ThemeFeedbackAction.studioCreate,
                                    _create,
                                  ),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(getLocalText.s('Create theme')),
                          ),
                          if (_service.portable != null)
                            OutlinedButton.icon(
                              key: const ValueKey('studio-import-text'),
                              style: studioMaterialTapStyle(context),
                              onPressed: _blocked
                                  ? null
                                  : studioAccepted(
                                      context,
                                      ThemeFeedbackAction.studioImport,
                                      _import,
                                    ),
                              icon: const Icon(Icons.upload_file_outlined),
                              label: Text(getLocalText.s('Import theme')),
                            ),
                          if (_service.community != null)
                            OutlinedButton.icon(
                              key: const ValueKey('studio-community'),
                              style: studioMaterialTapStyle(context),
                              onPressed: _blocked
                                  ? null
                                  : studioAccepted(
                                      context,
                                      ThemeFeedbackAction.studioBrowseCommunity,
                                      _community,
                                    ),
                              icon: const Icon(Icons.public_rounded),
                              label: Text(getLocalText.s('Community themes')),
                            ),
                        ],
                      ),
                      if (_service.feedback != null)
                        OutlinedButton.icon(
                          key: const ValueKey('studio-manage-feedback'),
                          onPressed: _blocked || _stale
                              ? null
                              : _reviewFeedback,
                          icon: const Icon(Icons.vibration_outlined),
                          label: Text(getLocalText.s('Manage local feedback')),
                        ),
                      BlockTitle(getLocalText.s('My themes')),
                      if (library.profiles.isEmpty)
                        Material(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(24),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.palette_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  getLocalText.s('Your themes live here.'),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  getLocalText.s(
                                    'Create a profile, preview it, then choose whether to apply it.',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        for (final item in _orderedProfiles(library))
                          _profileTile(context, library, item),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteCard extends StatelessWidget {
  const _PaletteCard({required this.colors, required this.name});
  final ColorScheme colors;
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    label: name,
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.primary,
                ),
                child: SizedBox.square(
                  dimension: 30,
                  child: Icon(
                    Icons.check_rounded,
                    color: colors.onPrimary,
                    size: 16,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 30,
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            name,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurface),
          ),
        ],
      ),
    ),
  );
}

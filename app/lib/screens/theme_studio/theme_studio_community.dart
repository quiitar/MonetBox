import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'theme_studio_services.dart';

String _catalogMessage(Object error) => switch (error) {
  StudioCommunityException(:final failure) => switch (failure) {
    StudioCommunityFailure.network => getLocalText.s(
      'Could not reach the theme catalog.',
    ),
    StudioCommunityFailure.tooLarge => getLocalText.s(
      'This catalog file is too large to open safely.',
    ),
    StudioCommunityFailure.invalidCatalog => getLocalText.s(
      'This theme catalog is invalid or unsupported.',
    ),
    StudioCommunityFailure.integrity => getLocalText.s(
      'This theme did not pass verification.',
    ),
  },
  _ => getLocalText.s('Something went wrong. Please try again.'),
};

/// The pinned catalog stays empty until the user actually chooses to browse.
/// Verification and selection do not write to the user's theme library.
class StudioCommunityScreen extends StatefulWidget {
  const StudioCommunityScreen({
    super.key,
    required this.catalog,
    required this.onTryTheme,
  });
  final StudioCommunityActions catalog;

  /// Open the verified candidate on a route above the catalog. Keeping the
  /// caller's editor entry point preserves the library's workspace lease and
  /// the catalog's pinned snapshot, detail page and list position. The caller
  /// must recheck `stillCurrent` after asynchronous library recovery, before
  /// navigating, so that a user who left the detail is not pulled back.
  final Future<void> Function(
    ThemeProfile profile,
    bool Function() stillCurrent,
  )
  onTryTheme;

  @override
  State<StudioCommunityScreen> createState() => _StudioCommunityScreenState();
}

class _StudioCommunityScreenState extends State<StudioCommunityScreen> {
  StudioCommunitySnapshot? _snapshot;
  bool _loading = false;
  String? _error;

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.catalog.browse();
      if (mounted) setState(() => _snapshot = result);
    } catch (error) {
      if (mounted) setState(() => _error = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry item,
  ) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CommunityDetail(
          catalog: widget.catalog,
          snapshot: snapshot,
          item: item,
          onTryTheme: widget.onTryTheme,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final theme = Theme.of(context);
    return Scaffold(
      key: const ValueKey('studio-community-screen'),
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Community themes'))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              key: const PageStorageKey('studio-community-list'),
              padding: const EdgeInsets.all(
                16,
              ), // bottom-inset: handled — body SafeArea consumes the navigation inset.
              children: [
                Text(
                  getLocalText.s(
                    'Load the verified catalog to explore themes. Pictures and theme files load only when you choose them.',
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  key: const ValueKey('studio-community-refresh'),
                  onPressed: _loading ? null : _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    snapshot == null
                        ? _error == null
                              ? getLocalText.s('Browse catalog')
                              : getLocalText.s('Retry')
                        : getLocalText.s('Refresh'),
                  ),
                ),
                if (_loading) ...[
                  const SizedBox(height: 8),
                  _CatalogProgress(label: getLocalText.s('Loading catalog…')),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 8),
                  _CatalogError(
                    message: error,
                    detail: snapshot == null
                        ? null
                        : getLocalText.s('Showing the last verified catalog.'),
                  ),
                ],
                if (snapshot case final pinned?) ...[
                  const SizedBox(height: 14),
                  if (pinned.isPreview)
                    Text(
                      getLocalText.s('Preview catalog'),
                      style: theme.textTheme.labelLarge,
                    ),
                  if (pinned.entries.isEmpty)
                    Text(getLocalText.s('No themes in this catalog yet.')),
                  for (final item in pinned.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ExpressivePressable(
                        key: ValueKey('studio-community-item-${item.id}'),
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        padding: const EdgeInsets.all(14),
                        onTap: () => _select(pinned, item),
                        child: Row(
                          children: [
                            Icon(
                              Icons.palette_outlined,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  Text(
                                    item.author,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunityDetail extends StatefulWidget {
  const _CommunityDetail({
    required this.catalog,
    required this.snapshot,
    required this.item,
    required this.onTryTheme,
  });
  final StudioCommunityActions catalog;
  final StudioCommunitySnapshot snapshot;
  final StudioCommunityEntry item;
  final Future<void> Function(
    ThemeProfile profile,
    bool Function() stillCurrent,
  )
  onTryTheme;

  @override
  State<_CommunityDetail> createState() => _CommunityDetailState();
}

class _CommunityDetailState extends State<_CommunityDetail> {
  ImageProvider? _image;
  ThemeProfile? _candidate;
  bool _loadingPreview = false;
  bool _reviewing = false;
  String? _previewError;
  String? _reviewError;

  bool get _busy => _loadingPreview || _reviewing;

  Future<void> _preview() async {
    if (_busy) return;
    setState(() {
      _loadingPreview = true;
      _previewError = null;
    });
    try {
      final image = await widget.catalog.fetchPreview(
        widget.snapshot,
        widget.item,
      );
      if (mounted) setState(() => _image = image);
    } catch (error) {
      if (mounted) setState(() => _previewError = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  Future<void> _review() async {
    if (_busy) return;
    final route = ModalRoute.of(context);
    bool stillCurrent() => mounted && route?.isCurrent == true;
    setState(() {
      _reviewing = true;
      _reviewError = null;
    });
    try {
      final profile =
          _candidate ??
          await widget.catalog.fetchTheme(widget.snapshot, widget.item);
      // A route that was popped is temporarily still mounted while its exit
      // transition finishes. A late verification must never reopen an editor
      // after the user chose Back.
      if (!stillCurrent()) return;
      _candidate = profile;
      await widget.onTryTheme(profile, stillCurrent);
    } catch (error) {
      if (mounted) setState(() => _reviewError = _catalogMessage(error));
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  Widget _pictureButton() => OutlinedButton.icon(
    key: const ValueKey('studio-community-preview-image'),
    onPressed: _busy ? null : _preview,
    icon: const Icon(Icons.image_outlined),
    label: Text(
      _previewError == null
          ? getLocalText.s('Show preview picture')
          : getLocalText.s('Retry preview picture'),
      textAlign: TextAlign.center,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    return Scaffold(
      key: const ValueKey('studio-community-detail'),
      appBar: ExpressiveTopBar(title: Text(getLocalText.s('Community theme'))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(
                16,
              ), // bottom-inset: handled — body SafeArea consumes the navigation inset.
              children: [
                Text(item.name, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  getLocalText.s('Catalog author: %s', item.author),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('studio-community-review'),
                  onPressed: _busy ? null : _review,
                  icon: const Icon(Icons.palette_outlined),
                  label: Text(
                    _reviewError == null
                        ? getLocalText.s('Try in studio')
                        : getLocalText.s('Retry opening theme'),
                    textAlign: TextAlign.center,
                  ),
                ),
                // Both explicit choices are close to the title even at
                // large text sizes; supplemental metadata stays below.
                if (_image == null) ...[
                  const SizedBox(height: 6),
                  _pictureButton(),
                ],
                if (_reviewing) ...[
                  const SizedBox(height: 10),
                  _CatalogProgress(label: getLocalText.s('Verifying theme…')),
                ],
                if (_reviewError case final error?) ...[
                  const SizedBox(height: 8),
                  _CatalogError(message: error),
                ],
                if (_loadingPreview) ...[
                  const SizedBox(height: 8),
                  _CatalogProgress(
                    label: getLocalText.s('Loading preview picture…'),
                  ),
                ],
                if (_previewError case final error?) ...[
                  const SizedBox(height: 8),
                  _CatalogError(message: error),
                ],
                if (_image case final image?) ...[
                  const SizedBox(height: 16),
                  Material(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(24),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            getLocalText.s('Preview picture'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 360),
                              child: Image(
                                image: image,
                                fit: BoxFit.contain,
                                semanticLabel: getLocalText.s(
                                  'Preview picture',
                                ),
                                errorBuilder: (context, _, _) => Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      getLocalText.s(
                                        'Preview image is unavailable.',
                                      ),
                                    ),
                                    _pictureButton(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  getLocalText.s(
                    'Try the theme as an unsaved draft. Saving and applying are separate actions.',
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                if (_image == null) ...[
                  const SizedBox(height: 4),
                  Text(
                    getLocalText.s(
                      'See a picture without opening the theme editor.',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                Text(getLocalText.s('License: %s', item.license)),
                Text(getLocalText.s('Theme format: v%d', item.profileVersion)),
                Text(getLocalText.s('Source: MonetBox community catalog')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogProgress extends StatelessWidget {
  const _CatalogProgress({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!MediaQuery.disableAnimationsOf(context)) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 6),
        ],
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.message, this.detail});
  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Material(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                    if (detail case final text?) ...[
                      const SizedBox(height: 4),
                      Text(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

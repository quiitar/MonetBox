import 'package:flutter/material.dart';

import '../../../models/home_design.dart';
import '../../../models/theme_personalization.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../ui/theme/theme_labels.dart';
import '../../../ui/theme/theme_feedback_scope.dart';

/// A short path to getting online without a persistent input field.
class SubscriptionsEmptyState extends StatelessWidget {
  const SubscriptionsEmptyState({
    super.key,
    required this.busy,
    required this.onAdd,
    this.onPickPublicTestServer,
    this.onGetWarp,
    this.showThemeAlias = false,
    this.feedbackManagedByOwner = false,
    this.design = HomeDesign.standard,
  });

  final HomeDesign design;
  final bool busy;
  final bool showThemeAlias;
  final bool feedbackManagedByOwner;
  final VoidCallback onAdd;
  final VoidCallback? onPickPublicTestServer;
  final VoidCallback? onGetWarp;

  Widget _heading(TextStyle? style) => Semantics(
    header: true,
    child: Text(getLocalText.s('Getting started'), style: style),
  );

  Widget _description(TextStyle? style) => Text(
    getLocalText.s('Add a subscription or a direct server link to get online.'),
    style: style,
  );

  Widget _add(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      key: const ValueKey('servers-empty-add'),
      onPressed: busy ? null : onAdd,
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        enableFeedback:
            !feedbackManagedByOwner ||
            ThemeFeedbackScope.maybeOf(context, listen: true) == null,
      ),
      icon: const Icon(Icons.add_rounded),
      label: showThemeAlias
          ? ThemeActionLabel(
              canonical: getLocalText.s('Add servers'),
              id: ThemeLabelId.sourceAddAlias,
            )
          : Text(getLocalText.s('Add servers'), textAlign: TextAlign.center),
    ),
  );

  bool get _hasLinks => onPickPublicTestServer != null || onGetWarp != null;

  Widget _links() => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      if (onPickPublicTestServer != null)
        TextButton(
          onPressed: busy ? null : onPickPublicTestServer,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 8),
            minimumSize: const Size(48, 48),
            alignment: AlignmentDirectional.centerStart,
          ),
          child: Text(getLocalText.s('Get Public Test Servers')),
        ),
      if (onGetWarp != null)
        TextButton(
          onPressed: busy ? null : onGetWarp,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 8),
            minimumSize: const Size(48, 48),
            alignment: AlignmentDirectional.centerStart,
          ),
          child: Text(getLocalText.s('Get free WARP servers')),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final description = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    switch (design) {
      case HomeDesign.editorial:
        return Column(
          key: const ValueKey('servers-empty-editorial'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            _heading(
              theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Divider(height: 24, color: colors.outlineVariant),
            _description(description),
            const SizedBox(height: 20),
            _add(context),
            if (_hasLinks) _links(),
          ],
        );
      case HomeDesign.instrument:
        return DecoratedBox(
          key: const ValueKey('servers-empty-instrument'),
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Material(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.folder_outlined,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _heading(
                          theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _description(description),
                  Divider(height: 24, color: colors.outlineVariant),
                  _add(context),
                  if (_hasLinks) _links(),
                ],
              ),
            ),
          ),
        );
      case HomeDesign.mosaic:
        return Column(
          key: const ValueKey('servers-empty-mosaic'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: colors.secondaryContainer,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(36),
                topEnd: Radius.circular(14),
                bottomStart: Radius.circular(22),
                bottomEnd: Radius.circular(36),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: const BorderRadiusDirectional.only(
                              topStart: Radius.circular(18),
                              topEnd: Radius.circular(8),
                              bottomStart: Radius.circular(8),
                              bottomEnd: Radius.circular(18),
                            ),
                          ),
                          child: SizedBox.square(
                            dimension: 54,
                            child: Icon(
                              Icons.folder_outlined,
                              size: 30,
                              color: colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _heading(
                      theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _description(
                      theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _add(context),
                  ],
                ),
              ),
            ),
            if (_hasLinks) _links(),
          ],
        );
      default:
        return Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heading(theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                _description(description),
                const SizedBox(height: 16),
                _add(context),
                if (_hasLinks) _links(),
              ],
            ),
          ),
        );
    }
  }
}

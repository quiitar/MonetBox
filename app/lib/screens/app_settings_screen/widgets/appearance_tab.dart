import 'dart:async';

import 'package:flutter/material.dart';

import '../../../main.dart';
import '../../../models/theme_feedback.dart';
import '../../../ui/theme/theme_feedback_scope.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/blocks.dart';
import '../../../widgets/dpad_radio_group.dart';
import '../../../widgets/expressive/expressive_theme.dart';
import '../../../widgets/expressive/accent_palette_picker.dart';
import '../../../widgets/expressive/expressive_widgets.dart';

/// Visual preferences use one exclusive brightness mode and one shared,
/// named accent palette. Layout and language remain on the same screen.
class AppearanceTab extends StatelessWidget {
  const AppearanceTab({
    super.key,
    required this.loaded,
    required this.allowRotation,
    this.showAllowRotation = true,
    required this.nodeListTwoColumns,
    required this.padding,
    required this.onAllowRotationChanged,
    required this.onNodeListTwoColumnsChanged,
  });

  final bool loaded;
  final bool allowRotation;
  final bool showAllowRotation;
  final bool nodeListTwoColumns;
  final EdgeInsets padding;
  final ValueChanged<bool> onAllowRotationChanged;
  final ValueChanged<bool> onNodeListTwoColumnsChanged;

  void _switch(BuildContext context, bool value, ValueChanged<bool> apply) {
    _selection(context, ThemeFeedbackAction.settingsGeneric);
    apply(value);
  }

  @override
  Widget build(BuildContext context) {
    ColorScheme preview(ExpressiveAppearance mode) => themeNotifier
        .previewTheme(
          appearance: mode,
          dynamicColor: themeNotifier.dynamicColor,
          platformBrightness: MediaQuery.platformBrightnessOf(context),
          accentPreset: themeNotifier.accentPreset,
        )
        .colorScheme;
    return _buildList(
      context,
      preview(ExpressiveAppearance.light),
      preview(ExpressiveAppearance.dark),
      preview(ExpressiveAppearance.amoled),
    );
  }

  // At narrow widths with enlarged text, the switch and leading decoration
  // otherwise leave only a few characters per line. Retain the original icon
  // in ordinary layouts; give the descriptive text priority here.
  bool _compactControls(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 400 &&
      MediaQuery.textScalerOf(context).scale(16) > 20;

  Widget _buildList(
    BuildContext context,
    ColorScheme light,
    ColorScheme dark,
    ColorScheme amoled,
  ) => ListView(
    padding: padding,
    children: [
      BlockTitle(getLocalText.s('Theme')),
      DpadRadioGroup<ExpressiveAppearance>(
        groupValue: themeNotifier.appearanceMode,
        onChanged: (mode) async {
          if (mode == null || mode == themeNotifier.appearanceMode) return;
          _selection(context, ThemeFeedbackAction.settingsAppearanceMode);
          try {
            await themeNotifier.setAppearanceMode(mode);
          } catch (_) {
            if (context.mounted) {
              showExpressiveSnack(
                context,
                getLocalText.s('Something went wrong. Please try again.'),
              );
            }
          }
        },
        child: Block(
          margin: EdgeInsets.zero,
          children: [
            for (final mode in ExpressiveAppearance.values)
              RadioListTile<ExpressiveAppearance>(
                enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
                value: mode,
                selected: themeNotifier.appearanceMode == mode,
                selectedTileColor: Theme.of(
                  context,
                ).colorScheme.secondaryContainer,
                activeColor: themeNotifier.appearanceMode == mode
                    ? Theme.of(context).colorScheme.onSecondaryContainer
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                controlAffinity: ListTileControlAffinity.trailing,
                title: Text(
                  switch (mode) {
                    ExpressiveAppearance.system => getLocalText.s('System'),
                    ExpressiveAppearance.light => getLocalText.s('Light'),
                    ExpressiveAppearance.dark => getLocalText.s('Dark'),
                    ExpressiveAppearance.amoled => getLocalText.s(
                      'AMOLED black',
                    ),
                  },
                  style: expressiveListTileInk(
                    context,
                    onSecondaryContainer: themeNotifier.appearanceMode == mode,
                  ),
                ),
                secondary: _ThemeSwatch(
                  samples: switch (mode) {
                    ExpressiveAppearance.system => [
                      (light.surface, light.primary),
                      (dark.surface, dark.primary),
                    ],
                    ExpressiveAppearance.light => [
                      (light.surface, light.primary),
                    ],
                    ExpressiveAppearance.dark => [(dark.surface, dark.primary)],
                    ExpressiveAppearance.amoled => [
                      (amoled.surface, amoled.primary),
                    ],
                  },
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      // Accent choice is independent of brightness mode. Manual presets
      // stay available when system colors cannot currently be chosen.
      BlockTitle(getLocalText.s('Color palette')),
      AccentPalettePicker(
        selectedPreset: themeNotifier.accentPreset,
        dynamicColor: themeNotifier.dynamicColor,
        dynamicColorAvailable: themeNotifier.dynamicColorAvailable,
        onChanged: (dynamicColor, preset) async {
          if (dynamicColor == themeNotifier.dynamicColor &&
              preset == themeNotifier.accentPreset) {
            return;
          }
          // The picker only exposes the wallpaper option when available.
          // Opening this screen never rewrites an unavailable preference.
          try {
            await themeNotifier.setAccentPalette(
              dynamicColor: dynamicColor,
              preset: preset,
            );
          } catch (_) {
            if (context.mounted) {
              showExpressiveSnack(
                context,
                getLocalText.s('Could not save color palette. Try again.'),
              );
            }
          }
        },
      ),
      BlockTitle(getLocalText.s('Interface design')),
      DpadRadioGroup<HomeDesign>(
        groupValue: themeNotifier.homeDesign,
        onChanged: (value) async {
          if (value == null || value == themeNotifier.homeDesign || !loaded) {
            return;
          }
          _selection(context, ThemeFeedbackAction.settingsGeneric);
          try {
            await themeNotifier.setHomeDesign(value);
          } catch (_) {
            if (context.mounted) {
              showExpressiveSnack(
                context,
                getLocalText.s('Something went wrong. Please try again.'),
              );
            }
          }
        },
        child: Block(
          margin: EdgeInsets.zero,
          children: [
            for (final design in HomeDesign.values)
              RadioListTile<HomeDesign>(
                key: ValueKey('home-design-${design.name}'),
                enabled: loaded,
                enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
                value: design,
                selected: themeNotifier.homeDesign == design,
                selectedTileColor: Theme.of(
                  context,
                ).colorScheme.secondaryContainer,
                activeColor: themeNotifier.homeDesign == design
                    ? Theme.of(context).colorScheme.onSecondaryContainer
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                controlAffinity: ListTileControlAffinity.trailing,
                title: Text(
                  switch (design) {
                    HomeDesign.standard => getLocalText.s('Default'),
                    HomeDesign.signal => getLocalText.s('Signal'),
                    HomeDesign.editorial => getLocalText.s('Poster'),
                    HomeDesign.compact => getLocalText.s('Section'),
                    HomeDesign.instrument => getLocalText.s('Axis'),
                    HomeDesign.mosaic => getLocalText.s('Mosaic'),
                    HomeDesign.prism => getLocalText.s('Prism'),
                    HomeDesign.obsidian => getLocalText.s('Obsidian'),
                  },
                  style: expressiveListTileInk(
                    context,
                    onSecondaryContainer: themeNotifier.homeDesign == design,
                  ),
                ),
              ),
          ],
        ),
      ),
      BlockTitle(getLocalText.s('Layout')),
      Block(
        margin: EdgeInsets.zero,
        children: [
          if (showAllowRotation)
            SwitchListTile(
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
              title: Text(
                getLocalText.s('Allow rotation'),
                style: expressiveListTileInk(context, supporting: !loaded),
              ),
              subtitle: Text(
                getLocalText.s(
                  'Rotate to landscape when the device turns — handy on tablets. Follows the system auto-rotate setting.',
                ),
                style: expressiveListTileInk(context, supporting: true),
              ),
              contentPadding: _compactControls(context)
                  ? const EdgeInsets.symmetric(horizontal: 8)
                  : null,
              secondary: _compactControls(context)
                  ? null
                  : const Icon(Icons.screen_rotation),
              value: allowRotation,
              onChanged: loaded
                  ? (next) => _switch(context, next, onAllowRotationChanged)
                  : null,
            ),
          SwitchListTile(
            enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
            title: Text(
              getLocalText.s('Two columns on wide screens'),
              style: expressiveListTileInk(context, supporting: !loaded),
            ),
            subtitle: Text(
              getLocalText.s(
                'Show the node list in two columns when the window is at least 600 dp wide (tablets, landscape, split-screen).',
              ),
              style: expressiveListTileInk(context, supporting: true),
            ),
            contentPadding: _compactControls(context)
                ? const EdgeInsets.symmetric(horizontal: 8)
                : null,
            secondary: _compactControls(context)
                ? null
                : const Icon(Icons.view_column_outlined),
            value: nodeListTwoColumns,
            onChanged: loaded
                ? (next) => _switch(context, next, onNodeListTwoColumnsChanged)
                : null,
          ),
        ],
      ),
      BlockTitle(getLocalText.s('Language')),
      DpadRadioGroup<String>(
        groupValue: LocaleController.I.setting,
        onChanged: (locale) {
          if (locale == null || locale == LocaleController.I.setting) return;
          _selection(context, ThemeFeedbackAction.settingsGeneric);
          unawaited(LocaleController.I.set(locale));
        },
        child: Block(
          margin: EdgeInsets.zero,
          children: [
            RadioListTile<String>(
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
              value: 'system',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(
                getLocalText.s('System default'),
                style: expressiveListTileInk(context),
              ),
              secondary: const Icon(Icons.language),
            ),
            // Endonyms are intentionally rendered in their own language.
            RadioListTile<String>(
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
              value: 'en',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(
                'English', // l10n-exempt: endonym
                style: expressiveListTileInk(context),
              ),
            ),
            RadioListTile<String>(
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
              value: 'ru',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(
                'Русский', // l10n-exempt: endonym
                style: expressiveListTileInk(context),
              ),
            ),
            RadioListTile<String>(
              enableFeedback: ThemeFeedbackScope.maybeOf(context) == null,
              value: 'zh',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(
                '中文（简体）', // l10n-exempt: endonym
                style: expressiveListTileInk(context),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A small palette specimen, not a second control. The system option shows
/// both surfaces, and AMOLED shows the actual black canvas.
class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.samples});

  final List<(Color surface, Color accent)> samples;

  @override
  Widget build(BuildContext context) {
    final border = Theme.of(context).colorScheme.outlineVariant;
    final radius = BorderRadius.circular(8);
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 28,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: radius),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (surface, accent) in samples)
              Expanded(
                child: ColoredBox(
                  color: surface,
                  child: Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 5),
                      child: Container(
                        width: double.infinity,
                        height: 3,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _selection(BuildContext context, ThemeFeedbackAction action) {
  final feedback = ThemeFeedbackScope.recordAccepted(
    context,
    action,
    stock: ThemeFeedbackStockCues.selectionWithClick,
    legacyMaterialTap: true,
  );
  if (!feedback.owned) HapticService.I.onSelection();
}

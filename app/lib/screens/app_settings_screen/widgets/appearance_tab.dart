import 'dart:async';

import 'package:flutter/material.dart';

import '../../../main.dart';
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

  void _switch(bool value, ValueChanged<bool> apply) {
    HapticService.I.onSelection();
    apply(value);
  }

  @override
  Widget build(BuildContext context) {
    ColorScheme preview(ExpressiveAppearance mode) => themeNotifier.previewTheme(
      appearance: mode,
      dynamicColor: themeNotifier.dynamicColor,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
      accentPreset: themeNotifier.accentPreset,
    ).colorScheme;
    return _buildList(
      context,
      preview(ExpressiveAppearance.light),
      preview(ExpressiveAppearance.dark),
      preview(ExpressiveAppearance.amoled),
    );
  }

  Widget _buildList(BuildContext context, ColorScheme light, ColorScheme dark, ColorScheme amoled) => ListView(
    padding: padding,
    children: [
      BlockTitle(getLocalText.s('Theme')),
      DpadRadioGroup<ExpressiveAppearance>(
        groupValue: themeNotifier.appearanceMode,
        onChanged: (mode) async {
          if (mode == null || mode == themeNotifier.appearanceMode) return;
          HapticService.I.onSelection();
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
                value: mode,
                controlAffinity: ListTileControlAffinity.trailing,
                title: Text(switch (mode) {
                  ExpressiveAppearance.system => getLocalText.s('System'),
                  ExpressiveAppearance.light => getLocalText.s('Light'),
                  ExpressiveAppearance.dark => getLocalText.s('Dark'),
                  ExpressiveAppearance.amoled => getLocalText.s('AMOLED black'),
                }),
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
      BlockTitle(getLocalText.s('Layout')),
      Block(
        margin: EdgeInsets.zero,
        children: [
          if (showAllowRotation)
            SwitchListTile(
              title: Text(getLocalText.s('Allow rotation')),
              subtitle: Text(
                getLocalText.s(
                  'Rotate to landscape when the device turns — handy on tablets. Follows the system auto-rotate setting.',
                ),
              ),
              secondary: const Icon(Icons.screen_rotation),
              value: allowRotation,
              onChanged: loaded
                  ? (next) => _switch(next, onAllowRotationChanged)
                  : null,
            ),
          SwitchListTile(
            title: Text(getLocalText.s('Two columns on wide screens')),
            subtitle: Text(
              getLocalText.s(
                'Show the node list in two columns when the window is at least 600 dp wide (tablets, landscape, split-screen).',
              ),
            ),
            secondary: const Icon(Icons.view_column_outlined),
            value: nodeListTwoColumns,
            onChanged: loaded
                ? (next) => _switch(next, onNodeListTwoColumnsChanged)
                : null,
          ),
        ],
      ),
      BlockTitle(getLocalText.s('Language')),
      DpadRadioGroup<String>(
        groupValue: LocaleController.I.setting,
        onChanged: (locale) {
          if (locale == null || locale == LocaleController.I.setting) return;
          HapticService.I.onSelection();
          unawaited(LocaleController.I.set(locale));
        },
        child: Block(
          margin: EdgeInsets.zero,
          children: [
            RadioListTile<String>(
              value: 'system',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text(getLocalText.s('System default')),
              secondary: const Icon(Icons.language),
            ),
            // Endonyms are intentionally rendered in their own language.
            const RadioListTile<String>(
              value: 'en',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text('English'), // l10n-exempt: endonym
            ),
            const RadioListTile<String>(
              value: 'ru',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text('Русский'), // l10n-exempt: endonym
            ),
            const RadioListTile<String>(
              value: 'zh',
              controlAffinity: ListTileControlAffinity.trailing,
              title: Text('中文（简体）'), // l10n-exempt: endonym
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

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../main.dart';
import '../../../services/haptic_service.dart';
import '../../../services/l10n/locale_controller.dart';
import '../../../widgets/blocks.dart';
import '../../../widgets/dpad_radio_group.dart';
import '../../../widgets/expressive/expressive_theme.dart';

/// Visual preferences use one exclusive theme choice and a separate system
/// palette switch. Layout and language stay available on the same screen.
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
  Widget build(BuildContext context) => ListView(
    padding: padding,
    children: [
      BlockTitle(getLocalText.s('Theme')),
      DpadRadioGroup<ExpressiveAppearance>(
        groupValue: themeNotifier.appearanceMode,
        onChanged: (mode) {
          if (mode == null || mode == themeNotifier.appearanceMode) return;
          HapticService.I.onSelection();
          unawaited(themeNotifier.setAppearanceMode(mode));
        },
        child: Block(
          margin: EdgeInsets.zero,
          children: [
            for (final mode in ExpressiveAppearance.values)
              RadioListTile<ExpressiveAppearance>(
                value: mode,
                title: Text(switch (mode) {
                  ExpressiveAppearance.system => getLocalText.s('System'),
                  ExpressiveAppearance.light => getLocalText.s('Light'),
                  ExpressiveAppearance.dark => getLocalText.s('Dark'),
                  ExpressiveAppearance.amoled => getLocalText.s('AMOLED black'),
                }),
                secondary: Icon(switch (mode) {
                  ExpressiveAppearance.system => Icons.brightness_auto_rounded,
                  ExpressiveAppearance.light => Icons.light_mode_outlined,
                  ExpressiveAppearance.dark => Icons.dark_mode_outlined,
                  ExpressiveAppearance.amoled => Icons.contrast_rounded,
                }),
              ),
            // Android 12+ on hardware that supplies a system palette.
            if (themeNotifier.dynamicColorAvailable)
              SwitchListTile(
                title: Text(getLocalText.s('System colors')),
                subtitle: Text(
                  getLocalText.s(
                    'Use the palette from your wallpaper (Material You, Android 12+).',
                  ),
                ),
                secondary: const Icon(Icons.palette_outlined),
                value: themeNotifier.dynamicColor,
                onChanged: (next) =>
                    _switch(next, themeNotifier.setDynamicColor),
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
              title: Text(getLocalText.s('System default')),
              secondary: const Icon(Icons.language),
            ),
            // Endonyms are intentionally rendered in their own language.
            const RadioListTile<String>(
              value: 'en',
              title: Text('English'), // l10n-exempt: endonym
            ),
            const RadioListTile<String>(
              value: 'ru',
              title: Text('Русский'), // l10n-exempt: endonym
            ),
            const RadioListTile<String>(
              value: 'zh',
              title: Text('中文（简体）'), // l10n-exempt: endonym
            ),
          ],
        ),
      ),
    ],
  );
}

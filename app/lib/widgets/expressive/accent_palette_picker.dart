import 'package:flutter/material.dart';

import '../../services/haptic_service.dart';
import '../../models/theme_feedback.dart';
import '../../ui/theme/theme_feedback_scope.dart';
import '../../services/l10n/locale_controller.dart';
import '../app_theme_seed.dart';
import '../dpad_radio_group.dart';
import 'expressive_theme.dart';
import 'expressive_widgets.dart';

/// An exclusive, named palette choice reused by first launch and Settings.
/// The caller owns draft/persistence. Wallpaper selection remembers the
/// manual preset; unsupported devices still render the remembered fallback.
class AccentPalettePicker extends StatelessWidget {
  const AccentPalettePicker({
    super.key,
    required this.selectedPreset,
    required this.dynamicColor,
    required this.dynamicColorAvailable,
    required this.onChanged,
  });

  final AccentPreset selectedPreset;
  final bool dynamicColor;
  final bool dynamicColorAvailable;
  final void Function(bool dynamicColor, AccentPreset preset) onChanged;

  static const _system = 'system';
  static const _gap = 3.0;

  String _name(AccentPreset preset) => switch (preset) {
    AccentPreset.copper => getLocalText.s('Copper'),
    AccentPreset.ocean => getLocalText.s('Ocean'),
    AccentPreset.forest => getLocalText.s('Forest'),
    AccentPreset.iris => getLocalText.s('Iris'),
    AccentPreset.rose => getLocalText.s('Rose'),
    AccentPreset.slate => getLocalText.s('Slate'),
  };

  bool get _usesWallpaper => dynamicColor && dynamicColorAvailable;

  void _select(BuildContext context, String? selection) {
    // When the remembered wallpaper preference is temporarily unavailable,
    // the fallback is checked but tapping that very tile means choosing it
    // manually. Normal radio choices cannot be deselected.
    final chosen = selection ?? selectedPreset.name;
    final nextDynamic = chosen == _system;
    final nextPreset = nextDynamic
        ? selectedPreset
        : AccentPreset.fromWire(chosen);
    if (nextDynamic == dynamicColor && nextPreset == selectedPreset) return;
    final feedback = ThemeFeedbackScope.recordAccepted(
      context,
      nextDynamic
          ? ThemeFeedbackAction.settingsDynamicColor
          : ThemeFeedbackAction.settingsAccent,
      stock: ThemeFeedbackStockCues.selection,
    );
    if (!feedback.owned) HapticService.I.onSelection();
    onChanged(nextDynamic, nextPreset);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selection = _usesWallpaper ? _system : selectedPreset.name;
    final labelStyle =
        theme.textTheme.titleSmall ?? const TextStyle(fontSize: 14);
    return DpadRadioGroup<String>(
      groupValue: selection,
      onChanged: (value) => _select(context, value),
      child: LayoutBuilder(
        builder: (context, box) {
          // Use two columns only when every translated, scaled label fits;
          // otherwise the options become one vertically scrolling list.
          final painter = TextPainter(
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          );
          var labelWidth = 0.0;
          try {
            for (final preset in AccentPreset.values) {
              painter.text = TextSpan(text: _name(preset), style: labelStyle);
              painter.layout();
              if (painter.width > labelWidth) labelWidth = painter.width;
            }
          } finally {
            painter.dispose();
          }
          // 28dp specimen, 48dp radio target, gutters + leading/trailing
          // gaps and a small typographic safety margin.
          final columns =
              box.hasBoundedWidth &&
                  (box.maxWidth - _gap) / 2 >= 120 + labelWidth
              ? 2
              : 1;
          final rows = (AccentPreset.values.length / columns).ceil();

          Widget tile(AccentPreset preset, int index) {
            final row = index ~/ columns;
            final column = index % columns;
            const outer = Radius.circular(24);
            const inner = Radius.circular(6);
            final radius = columns == 1
                ? expressiveIslandRadius(row, rows)
                : BorderRadiusDirectional.only(
                    topStart: row == 0 && column == 0 ? outer : inner,
                    topEnd: row == 0 && column == columns - 1 ? outer : inner,
                    bottomStart: row == rows - 1 && column == 0 ? outer : inner,
                    bottomEnd: row == rows - 1 && column == columns - 1
                        ? outer
                        : inner,
                  );
            final checked = selection == preset.name;
            return _PaletteTile(
              key: ValueKey('accent-palette-${preset.name}'),
              value: preset.name,
              title: _name(preset),
              secondary: _PaletteSpecimen(
                preset: preset,
                brightness: theme.brightness,
              ),
              checked: checked,
              borderRadius: radius,
              toggleable: checked && dynamicColor && !dynamicColorAvailable,
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dynamicColorAvailable) ...[
                _PaletteTile(
                  key: const ValueKey('accent-palette-system'),
                  value: _system,
                  title: getLocalText.s('System colors'),
                  subtitle: getLocalText.s(
                    'Use the palette from your wallpaper (Material You, Android 12+).',
                  ),
                  secondary: const ExcludeSemantics(
                    child: Icon(Icons.wallpaper_outlined, size: 28),
                  ),
                  checked: _usesWallpaper,
                  borderRadius: BorderRadius.circular(24),
                ),
                const SizedBox(height: 8),
              ] else if (dynamicColor) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    getLocalText.s(
                      'Wallpaper colors unavailable. Using your saved palette.',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              for (var row = 0; row < rows; row++) ...[
                if (row > 0) const SizedBox(height: _gap),
                if (columns == 1)
                  tile(AccentPreset.values[row], row)
                else
                  Row(
                    children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: _gap),
                        Expanded(
                          child: tile(
                            AccentPreset.values[row * columns + col],
                            row * columns + col,
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PaletteTile extends StatelessWidget {
  const _PaletteTile({
    super.key,
    required this.value,
    required this.title,
    required this.secondary,
    required this.checked,
    required this.borderRadius,
    this.toggleable = false,
    this.subtitle,
  });

  final String value;
  final String title;
  final Widget secondary;
  final bool checked;
  final BorderRadiusGeometry borderRadius;
  final bool toggleable;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = checked ? colors.onSecondaryContainer : colors.onSurface;
    return Material(
      animationDuration: Duration.zero,
      color: checked ? colors.secondaryContainer : colors.surfaceContainerLow,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: RadioListTile<String>(
        value: value,
        toggleable: toggleable,
        activeColor: ink,
        controlAffinity: ListTileControlAffinity.trailing,
        title: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(color: ink),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: checked ? ink : colors.onSurfaceVariant,
                ),
              ),
        secondary: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: secondary,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        horizontalTitleGap: 8,
        minLeadingWidth: 28,
        minTileHeight: 48,
        minVerticalPadding: 8,
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        enableFeedback: false, // one explicit selection haptic in the owner
      ),
    );
  }
}

/// The swatch is decorative, not a clickable second control. Its roles are
/// generated by the actual shell theme, rather than a guessed RGB chip.
class _PaletteSpecimen extends StatelessWidget {
  const _PaletteSpecimen({required this.preset, required this.brightness});

  final AccentPreset preset;
  final Brightness brightness;

  static final _schemes = <(AccentPreset, Brightness), ColorScheme>{};

  @override
  Widget build(BuildContext context) {
    final colors = _schemes.putIfAbsent(
      (preset, brightness),
      () => expressiveTheme(
        brightness: brightness,
        seed: preset.seed,
      ).colorScheme,
    );
    return ExcludeSemantics(
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Container(
          width: 15,
          height: 15,
          decoration: BoxDecoration(
            color: colors.primary,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../main.dart';
import '../../services/haptic_service.dart';
import '../../services/l10n/locale_controller.dart';
import '../../ui/app_brand.dart';
import '../../widgets/app_theme_seed.dart';
import '../../widgets/blocks.dart';
import '../../widgets/dpad_radio_group.dart';
import '../../widgets/expressive/accent_palette_picker.dart';
import '../../widgets/expressive/expressive_theme.dart';
import '../home/widgets/expressive_vpn_button.dart';

/// The parent owns this draft until the setup is explicitly finished.
/// Changing choices never changes ThemeNotifier or the persisted settings.
@immutable
class OnboardingAppearanceDraft {
  const OnboardingAppearanceDraft({
    required this.appearance,
    required this.dynamicColor,
    this.accentPreset = AccentPreset.copper,
  });

  factory OnboardingAppearanceDraft.fromNotifier(ThemeNotifier notifier) =>
      OnboardingAppearanceDraft(
        appearance: notifier.appearanceMode,
        dynamicColor: notifier.dynamicColor,
        accentPreset: notifier.accentPreset,
      );

  final ExpressiveAppearance appearance;
  final bool dynamicColor;
  final AccentPreset accentPreset;

  OnboardingAppearanceDraft copyWith({
    ExpressiveAppearance? appearance,
    bool? dynamicColor,
    AccentPreset? accentPreset,
  }) => OnboardingAppearanceDraft(
    appearance: appearance ?? this.appearance,
    dynamicColor: dynamicColor ?? this.dynamicColor,
    accentPreset: accentPreset ?? this.accentPreset,
  );
}

/// A scroll-compatible setup body. The parent applies its draft to an
/// AnimatedTheme around the complete route, including the footer.
class OnboardingAppearanceStep extends StatelessWidget {
  const OnboardingAppearanceStep({
    super.key,
    required this.draft,
    required this.onChanged,
    this.notifier,
  });

  final OnboardingAppearanceDraft draft;
  final ValueChanged<OnboardingAppearanceDraft> onChanged;
  final ThemeNotifier? notifier;

  String _label(ExpressiveAppearance mode) => switch (mode) {
    ExpressiveAppearance.system => getLocalText.s('System'),
    ExpressiveAppearance.light => getLocalText.s('Light'),
    ExpressiveAppearance.dark => getLocalText.s('Dark'),
    ExpressiveAppearance.amoled => getLocalText.s('AMOLED black'),
  };

  @override
  Widget build(BuildContext context) {
    final host = notifier ?? themeNotifier;
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final brightness = MediaQuery.platformBrightnessOf(context);
        ThemeData preview(ExpressiveAppearance appearance) => host.previewTheme(
          appearance: appearance,
          dynamicColor: draft.dynamicColor,
          accentPreset: draft.accentPreset,
          platformBrightness: brightness,
        );
        final selected = preview(draft.appearance);
        final light = preview(ExpressiveAppearance.light).colorScheme;
        final dark = preview(ExpressiveAppearance.dark).colorScheme;
        final amoled = preview(ExpressiveAppearance.amoled).colorScheme;

        final specimen = _AppearanceSpecimen(
          key: const ValueKey('onboarding-appearance-preview'),
          theme: selected,
        );
        return LayoutBuilder(
          builder: (context, box) {
            // The route itself is a live preview. On narrow screens and at
            // large text sizes, don't let an ornamental specimen hide the
            // actual appearance/palette controls below the first fold.
            final controlsFirst =
                box.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(16) > 20;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!controlsFirst) specimen,
                BlockTitle(getLocalText.s('Theme')),
                DpadRadioGroup<ExpressiveAppearance>(
                  groupValue: draft.appearance,
                  onChanged: (mode) {
                    if (mode == null || mode == draft.appearance) return;
                    HapticService.I.onSelection();
                    onChanged(draft.copyWith(appearance: mode));
                  },
                  child: Block(
                    margin: EdgeInsets.zero,
                    children: [
                      for (final mode in ExpressiveAppearance.values)
                        RadioListTile<ExpressiveAppearance>(
                          key: ValueKey('onboarding-appearance-${mode.name}'),
                          value: mode,
                          controlAffinity: ListTileControlAffinity.trailing,
                          title: Text(_label(mode)),
                          secondary: _AppearanceModeMark(
                            schemes: switch (mode) {
                              ExpressiveAppearance.system => [light, dark],
                              ExpressiveAppearance.light => [light],
                              ExpressiveAppearance.dark => [dark],
                              ExpressiveAppearance.amoled => [amoled],
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                BlockTitle(getLocalText.s('Color palette')),
                AccentPalettePicker(
                  selectedPreset: draft.accentPreset,
                  dynamicColor: draft.dynamicColor,
                  dynamicColorAvailable: host.dynamicColorAvailable,
                  onChanged: (dynamicColor, preset) {
                    onChanged(
                      draft.copyWith(
                        dynamicColor: dynamicColor,
                        accentPreset: preset,
                      ),
                    );
                  },
                ),
                if (controlsFirst) ...[const SizedBox(height: 16), specimen],
              ],
            );
          },
        );
      },
    );
  }
}

/// One compact, explicitly labelled live specimen of the real MonetBox
/// control, palette and typography. Not an operable VPN button or fake server.
class _AppearanceSpecimen extends StatelessWidget {
  const _AppearanceSpecimen({super.key, required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final colors = theme.colorScheme;
    return Theme(
      data: theme,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                getLocalText.s('Preview'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: Row(
                  children: [
                    // A miniature only; the excluded preview has no hit or
                    // keyboard target. Static frames track each palette
                    // immediately and never start the real VPN.
                    ExcludeFocus(
                      child: IgnorePointer(
                        child: SizedBox.square(
                          dimension: 92,
                          child: FittedBox(
                            child: MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(disableAnimations: true),
                              child: ExpressiveVpnButton(
                                label: getLocalText.s('Connect'),
                                icon: Icons.power_settings_new_rounded,
                                active: false,
                                transitioning: false,
                                onPressed: () {},
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kAppName, style: theme.textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final (index, color) in [
                                colors.primary,
                                colors.primaryContainer,
                                colors.secondaryContainer,
                                colors.surfaceContainerHighest,
                              ].indexed) ...[
                                if (index > 0) const SizedBox(width: 4),
                                Expanded(
                                  child: Container(
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                  ),
                                ),
                              ],
                            ],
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
  }
}

/// The system choice shows light and dark; AMOLED has its actual black canvas.
class _AppearanceModeMark extends StatelessWidget {
  const _AppearanceModeMark({required this.schemes});

  final List<ColorScheme> schemes;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(9);
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 28,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: radius),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final scheme in schemes)
              Expanded(
                child: ColoredBox(
                  color: scheme.surface,
                  child: Align(
                    alignment: AlignmentDirectional.bottomStart,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 5),
                      child: Container(
                        width: double.infinity,
                        height: 3,
                        decoration: BoxDecoration(
                          color: scheme.primary,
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

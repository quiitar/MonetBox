import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/get_local_text.dart';
import '../../services/l10n/locale_controller.dart';
import '../../services/l10n/plural_resolver.dart';
import '../../services/theme_studio/strict_theme_json.dart'
    show ThemeFormatException;
import '../../services/theme_studio/theme_text.dart';
import '../../widgets/expressive/expressive_widgets.dart';
import 'theme_studio_controls.dart';
import 'theme_studio_feedback_binding.dart';

String studioShapeLabel(ThemeShapeFamily shape) => switch (shape) {
  ThemeShapeFamily.rounded => getLocalText.s('Rounded'),
  ThemeShapeFamily.soft => getLocalText.s('Soft'),
  ThemeShapeFamily.expressive => getLocalText.s('Expressive'),
};
String studioHeroLabel(ThemeHero hero) => switch (hero) {
  ThemeHero.cookie => getLocalText.s('Cookie'),
  ThemeHero.squircle => getLocalText.s('Squircle'),
  ThemeHero.rounded => getLocalText.s('Rounded'),
};
String studioMotionLabel(ThemeMotion value) => switch (value) {
  ThemeMotion.normal => getLocalText.s('Normal'),
  ThemeMotion.subtle => getLocalText.s('Subtle'),
  ThemeMotion.off => getLocalText.s('Off'),
};

String studioComponentLabel(ThemeComponentId id) => switch (id) {
  ThemeComponentId.card => getLocalText.s('Cards'),
  ThemeComponentId.routeCard => getLocalText.s('Route card'),
  ThemeComponentId.sourceCard => getLocalText.s('Source card'),
  ThemeComponentId.nodeRow => getLocalText.s('Server rows'),
  ThemeComponentId.island => getLocalText.s('Settings groups'),
  ThemeComponentId.sheet => getLocalText.s('Bottom sheets'),
  ThemeComponentId.dockSurface => getLocalText.s('Navigation bar'),
  ThemeComponentId.dockIndicator => getLocalText.s('Navigation indicator'),
  ThemeComponentId.titlePill => getLocalText.s('Title pill'),
  ThemeComponentId.snack => getLocalText.s('Notifications'),
  ThemeComponentId.hero => getLocalText.s('Connection button'),
};

String _componentFieldLabel(ThemeComponentField field) => switch (field) {
  ThemeComponentField.shapeFamily => getLocalText.s('Shape'),
  ThemeComponentField.cornerRadiusDp => getLocalText.s('Corner radius'),
  ThemeComponentField.seamDp => getLocalText.s('Inner corners'),
  ThemeComponentField.paddingDp => getLocalText.s('Padding'),
  ThemeComponentField.gapDp => getLocalText.s('Spacing'),
  ThemeComponentField.minRowHeightDp => getLocalText.s('Minimum row height'),
  ThemeComponentField.idleShape => getLocalText.s('Disconnected shape'),
  ThemeComponentField.connectedShape => getLocalText.s('Connected shape'),
  ThemeComponentField.cookieLobes => getLocalText.s('Cookie lobes'),
  ThemeComponentField.cookieAmplitudePermille => getLocalText.s('Lobe depth'),
};

String studioMotionGroupLabel(ThemeMotionGroup group) => switch (group) {
  ThemeMotionGroup.press => getLocalText.s('Press feedback'),
  ThemeMotionGroup.nav => getLocalText.s('Navigation'),
  ThemeMotionGroup.hero => getLocalText.s('Connection button'),
  ThemeMotionGroup.sheets => getLocalText.s('Bottom sheets'),
  ThemeMotionGroup.expand => getLocalText.s('Expansion'),
  ThemeMotionGroup.reorder => getLocalText.s('Reordering'),
  ThemeMotionGroup.refresh => getLocalText.s('Refresh'),
};

String _motionHint(ThemeMotionGroup group) => switch (group) {
  ThemeMotionGroup.press => getLocalText.s('Tap a control in the preview.'),
  ThemeMotionGroup.nav => getLocalText.s('Switch tabs in the preview.'),
  ThemeMotionGroup.hero => getLocalText.s(
    'Tap the demo connection button. Tap again to interrupt.',
  ),
  ThemeMotionGroup.sheets => getLocalText.s('Open the example import sheet.'),
  ThemeMotionGroup.expand => getLocalText.s('Open and close a settings group.'),
  ThemeMotionGroup.reorder => getLocalText.s(
    'Drag a demo server to another position.',
  ),
  ThemeMotionGroup.refresh => getLocalText.s(
    'Tap refresh. Tap again to stop the demo.',
  ),
};

Future<T?> _pick<T>(
  BuildContext context, {
  required String title,
  required List<T> values,
  required T selected,
  required String Function(T) label,
  required String prefix,
}) => showDialog<T>(
  context: context,
  builder: (ctx) => SimpleDialog(
    title: Text(title),
    children: [
      for (final option in values)
        ExpressivePressable(
          key: ValueKey(
            'studio-$prefix-${option is Enum ? option.name : option}',
          ),
          feedbackAction: prefix == 'component'
              ? ThemeFeedbackAction.studioSelectComponent
              : ThemeFeedbackAction.studioEditField,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          onTap: () => Navigator.pop(ctx, option),
          child: Row(
            children: [
              Expanded(child: Text(label(option))),
              if (option == selected) const Icon(Icons.check_rounded),
            ],
          ),
        ),
    ],
  ),
);

/// Advanced overrides are sparse and are rebuilt through the same model
/// validator as packages, rather than maintaining an independent UI schema.
class StudioComponentControls extends StatelessWidget {
  const StudioComponentControls({
    super.key,
    required this.profile,
    required this.selected,
    required this.onSelect,
    required this.onChanged,
  });

  final ThemeProfile profile;
  final ThemeComponentId selected;
  final ValueChanged<ThemeComponentId> onSelect;
  final ValueChanged<ThemeProfile> onChanged;

  void _change(ThemeComponentField field, Object value) {
    final values = <String, Object?>{
      ...?profile.personalization.components[selected]?.toJson(),
      field.name: value,
    };
    onChanged(
      profile.copyWith(
        personalization: profile.personalization.withComponent(
          selected,
          ThemeComponentCustomization.fromJson(selected, values),
        ),
      ),
    );
  }

  VoidCallback? _reset(ThemeComponentField field) =>
      profile.personalization.components[selected]?.toJson().containsKey(
            field.name,
          ) ==
          true
      ? () => onChanged(
          profile.copyWith(
            personalization: profile.personalization.resetComponentField(
              selected,
              field,
            ),
          ),
        )
      : null;

  Widget _field(ThemeComponentField field) {
    final values = profile.personalization.components[selected]?.toJson();
    final raw = values?[field.name];
    final inherited = raw == null;
    final key = 'component-${selected.name}-${field.name}';
    final label = _componentFieldLabel(field);
    switch (field) {
      case ThemeComponentField.shapeFamily:
        return StudioChoices(
          label: label,
          options: ThemeShapeFamily.values,
          selected: raw == null
              ? profile.appearance.shapeFamily
              : ThemeShapeFamily.values.byName(raw as String),
          caption: studioShapeLabel,
          onChanged: (v) => _change(field, v.name),
          keyPrefix: key,
          onReset: _reset(field),
        );
      case ThemeComponentField.idleShape:
      case ThemeComponentField.connectedShape:
        return StudioChoices(
          label: label,
          options: ThemeHero.values,
          selected: raw == null
              ? profile.appearance.hero
              : ThemeHero.values.byName(raw as String),
          caption: studioHeroLabel,
          onChanged: (v) => _change(field, v.name),
          keyPrefix: key,
          onReset: _reset(field),
        );
      default:
        final (min, max, fallback) = switch (field) {
          ThemeComponentField.cornerRadiusDp =>
            selected == ThemeComponentId.dockIndicator
                ? (12, 16, 16)
                : (16, 32, profile.appearance.cornerRadiusDp),
          ThemeComponentField.seamDp => (4, 12, 6),
          ThemeComponentField.paddingDp => (
            8,
            24,
            profile.appearance.spacingDp,
          ),
          ThemeComponentField.gapDp => (2, 16, 8),
          ThemeComponentField.minRowHeightDp => (48, 72, 56),
          ThemeComponentField.cookieLobes => (6, 10, 8),
          ThemeComponentField.cookieAmplitudePermille => (30, 60, 48),
          _ => (16, 32, 24),
        };
        return StudioSlider(
          label: label,
          min: min,
          max: max,
          value: raw as int? ?? fallback,
          inherited: inherited,
          display: field == ThemeComponentField.cookieLobes
              ? (v) => v.toString()
              : field == ThemeComponentField.cookieAmplitudePermille
              ? studioPercent
              : studioDp,
          onChanged: (v) => _change(field, v),
          controlKey: key,
          onReset: _reset(field),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      Text(
        getLocalText.s('Component details'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 6),
      Text(
        getLocalText.s(
          'Individual controls may inherit the global appearance.',
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('studio-pick-component'),
        onPressed: () async {
          final next = await _pick(
            context,
            title: getLocalText.s('Component details'),
            values: ThemeComponentId.values,
            selected: selected,
            label: studioComponentLabel,
            prefix: 'component',
          );
          if (next != null && context.mounted) onSelect(next);
        },
        icon: const Icon(Icons.dashboard_customize_outlined),
        label: Text(studioComponentLabel(selected)),
      ),
      const SizedBox(height: 10),
      for (final field in ThemeComponentCustomization.fieldsFor(selected))
        _field(field),
      if (profile.personalization.components.containsKey(selected))
        TextButton(
          onPressed: () => onChanged(
            profile.copyWith(
              personalization: profile.personalization.withComponent(
                selected,
                null,
              ),
            ),
          ),
          child: Text(getLocalText.s('Reset component')),
        ),
    ],
  );
}

class StudioMotionControls extends StatelessWidget {
  const StudioMotionControls({
    super.key,
    required this.profile,
    required this.selected,
    required this.onSelect,
    required this.onChanged,
    required this.onTry,
  });

  final ThemeProfile profile;
  final ThemeMotionGroup selected;
  final ValueChanged<ThemeMotionGroup> onSelect;
  final ValueChanged<ThemeProfile> onChanged;
  final ValueChanged<ThemeMotionGroup> onTry;

  void _change(ThemeMotionField field, Object value) {
    final values = <String, Object?>{
      ...?profile.personalization.motion[selected]?.toJson(),
      field.name: value,
    };
    onChanged(
      profile.copyWith(
        personalization: profile.personalization.withMotion(
          selected,
          ThemeMotionCustomization.fromJson(selected, values),
        ),
      ),
    );
  }

  VoidCallback? _reset(ThemeMotionField field) =>
      profile.personalization.motion[selected]?.toJson().containsKey(
            field.name,
          ) ==
          true
      ? () => onChanged(
          profile.copyWith(
            personalization: profile.personalization.resetMotionField(
              selected,
              field,
            ),
          ),
        )
      : null;

  Widget _field(BuildContext context, ThemeMotionField field) {
    final raw = profile.personalization.motion[selected]?.toJson()[field.name];
    final base = 'motion-${selected.name}-${field.name}';
    switch (field) {
      case ThemeMotionField.enabled:
        return Row(
          children: [
            Expanded(child: Text(getLocalText.s('Enable movement'))),
            Switch(
              key: ValueKey('studio-$base'),
              value: raw as bool? ?? true,
              onChanged: (v) => _change(field, v),
            ),
            if (_reset(field) != null)
              IconButton(
                tooltip: getLocalText.s('Reset'),
                onPressed: _reset(field),
                icon: const Icon(Icons.restart_alt_rounded),
              ),
          ],
        );
      case ThemeMotionField.durationPermille:
        return StudioSlider(
          label: getLocalText.s('Relative duration'),
          value: raw as int? ?? 1000,
          min: 750,
          max: 1250,
          display: studioPercent,
          inherited: raw == null,
          onChanged: (v) => _change(field, v),
          controlKey: base,
          onReset: _reset(field),
        );
      case ThemeMotionField.intensityPermille:
        return StudioSlider(
          label: getLocalText.s('Movement intensity'),
          value: raw as int? ?? 1000,
          min: 0,
          max: 1000,
          display: studioPercent,
          inherited: raw == null,
          onChanged: (v) => _change(field, v),
          controlKey: base,
          onReset: _reset(field),
        );
      case ThemeMotionField.spatialStyle:
        return StudioChoices(
          label: getLocalText.s('Movement response'),
          options: ThemeSpatialStyle.values,
          selected: raw == null
              ? ThemeSpatialStyle.spring
              : ThemeSpatialStyle.values.byName(raw as String),
          caption: (v) => v == ThemeSpatialStyle.spring
              ? getLocalText.s('Spring')
              : getLocalText.s('Settle'),
          onChanged: (v) => _change(field, v.name),
          keyPrefix: base,
          onReset: _reset(field),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StudioChoices(
        label: getLocalText.s('Motion'),
        options: ThemeMotion.values,
        selected: profile.appearance.motion,
        caption: studioMotionLabel,
        keyPrefix: 'motion',
        onChanged: (v) => onChanged(
          profile.copyWith(appearance: profile.appearance.copyWith(motion: v)),
        ),
      ),
      if (MediaQuery.disableAnimationsOf(context) ||
          profile.appearance.motion == ThemeMotion.off)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            getLocalText.s('Reduced movement takes priority in the preview.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      const Divider(),
      Text(
        getLocalText.s('Action details'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('studio-pick-motion'),
        onPressed: () async {
          final next = await _pick(
            context,
            title: getLocalText.s('Action details'),
            values: ThemeMotionGroup.values,
            selected: selected,
            label: studioMotionGroupLabel,
            prefix: 'motion-group',
          );
          if (next != null && context.mounted) onSelect(next);
        },
        icon: const Icon(Icons.motion_photos_on_outlined),
        label: Text(studioMotionGroupLabel(selected)),
      ),
      const SizedBox(height: 10),
      for (final field in ThemeMotionCustomization.fieldsFor(selected))
        _field(context, field),
      if (profile.personalization.motion.containsKey(selected))
        TextButton(
          onPressed: () => onChanged(
            profile.copyWith(
              personalization: profile.personalization.withMotion(
                selected,
                null,
              ),
            ),
          ),
          child: Text(getLocalText.s('Reset action')),
        ),
      FilledButton.tonalIcon(
        key: const ValueKey('studio-try-motion'),
        style: studioMaterialTapStyle(context),
        onPressed: studioAccepted(
          context,
          ThemeFeedbackAction.studioPreview,
          () => onTry(selected),
        ),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(getLocalText.s('Try motion')),
      ),
      const SizedBox(height: 6),
      Text(_motionHint(selected), style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

String _canonicalKey(ThemeLabelId id) => switch (id) {
  ThemeLabelId.navHome => 'Home',
  ThemeLabelId.navServers => 'Servers',
  ThemeLabelId.navSettings => 'Settings',
  ThemeLabelId.navRoutes => 'Routes',
  ThemeLabelId.serversTabNodes => 'Nodes',
  ThemeLabelId.serversTabSources => 'Sources',
  ThemeLabelId.settingsAppearance => 'Appearance',
  ThemeLabelId.settingsStudio => 'Theme Studio',
  ThemeLabelId.homeConnectAlias => 'Connect',
  ThemeLabelId.homeDisconnectAlias => 'Disconnect',
  ThemeLabelId.sourceAddAlias => 'Add servers',
  ThemeLabelId.sourceRefreshAlias => 'Refresh',
};

final _labelDictionaries = <ThemeLabelLocale, Future<GetLocalText?>>{};

Future<GetLocalText?> _labelDictionary(ThemeLabelLocale locale) =>
    _labelDictionaries.putIfAbsent(locale, () async {
      if (locale == ThemeLabelLocale.en) return null;
      try {
        final raw = await rootBundle.loadString(
          'assets/l10n/${locale.name}/ui.json',
        );
        final dictionary = jsonDecode(raw) as Map<String, dynamic>;
        return GetLocalText(
          dictionary,
          locale == ThemeLabelLocale.ru
              ? const RuPluralResolver()
              : const ZhPluralResolver(),
        );
      } catch (_) {
        return null;
      }
    });

String _language(ThemeLabelLocale locale) => switch (locale) {
  ThemeLabelLocale.en => getLocalText.s('English'),
  ThemeLabelLocale.ru => 'Русский', // l10n-exempt: endonym
  ThemeLabelLocale.zh => '简体中文', // l10n-exempt: endonym
};

class StudioLabelControls extends StatelessWidget {
  const StudioLabelControls({
    super.key,
    required this.profile,
    required this.locale,
    required this.onLocaleChanged,
    required this.onChanged,
  });

  final ThemeProfile profile;
  final ThemeLabelLocale locale;
  final ValueChanged<ThemeLabelLocale> onLocaleChanged;
  final ValueChanged<ThemeProfile> onChanged;

  Future<void> _edit(
    BuildContext context,
    ThemeLabelId id,
    String canonical,
  ) async {
    final previous = profile.personalization.labelOverride(id, locale);
    final result = await showDialog<({String? value})>(
      context: context,
      builder: (_) => _LabelDialog(
        id: id,
        locale: locale,
        personalization: profile.personalization,
        canonical: canonical,
        previous: previous,
      ),
    );
    if (result != null && context.mounted) {
      onChanged(
        profile.copyWith(
          personalization: profile.personalization.withLabel(
            id,
            locale,
            result.value,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      Text(
        getLocalText.s('Custom labels'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 4),
      Text(
        getLocalText.s(
          'Only these labels can change. Actions keep their original meaning.',
        ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      StudioChoices(
        label: getLocalText.s('Label language'),
        options: ThemeLabelLocale.values,
        selected: locale,
        caption: _language,
        onChanged: onLocaleChanged,
        keyPrefix: 'label-locale',
      ),
      if ((Localizations.maybeLocaleOf(context)?.languageCode ??
              LocaleController.I.effective.languageCode) !=
          locale.name)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            getLocalText.s('Preview uses the app language.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      FutureBuilder<GetLocalText?>(
        key: ValueKey(locale),
        future: _labelDictionary(locale),
        builder: (context, snapshot) {
          final dictionary = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done &&
              locale != ThemeLabelLocale.en) {
            return Text(getLocalText.s('Loading…'));
          }
          String canonical(ThemeLabelId id) {
            final key = _canonicalKey(id);
            return dictionary?.s(key) ?? key;
          }

          return Column(
            children: [
              for (final id in ThemeLabelId.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: ExpressivePressable(
                    key: ValueKey('studio-label-${id.name}'),
                    feedbackAction: ThemeFeedbackAction.studioEditField,
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                    padding: const EdgeInsets.all(12),
                    onTap: () => _edit(context, id, canonical(id)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  canonical(id),
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  profile.personalization.labelOverride(
                                        id,
                                        locale,
                                      ) ??
                                      getLocalText.s('Default'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.edit_outlined, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _LabelDialog extends StatefulWidget {
  const _LabelDialog({
    required this.id,
    required this.locale,
    required this.personalization,
    required this.canonical,
    required this.previous,
  });
  final ThemeLabelId id;
  final ThemeLabelLocale locale;
  final ThemePersonalization personalization;
  final String canonical;
  final String? previous;

  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final _field = TextEditingController(text: widget.previous ?? '');

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  bool get _valid {
    final value = _field.text.trim();
    if (value.isEmpty) return false;
    try {
      validateThemeName(value, maxScalars: widget.id.maxCodePoints);
      widget.personalization.withLabel(widget.id, widget.locale, value);
      return true;
    } on ThemeFormatException {
      return false;
    } on ThemeProfileFormatException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.canonical),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.id.requiresVisibleCanonical)
          Text(
            getLocalText.s('The original action stays visible and accessible.'),
          ),
        TextField(
          key: const ValueKey('studio-label-input'),
          controller: _field,
          maxLines: 1,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: getLocalText.s('Custom label'),
            helperText: getLocalText.s(
              r'%1$d / %2$d characters',
              _field.text.runes.length,
              widget.id.maxCodePoints,
            ),
            helperMaxLines: 2,
            errorMaxLines: 3,
            errorText: _field.text.isNotEmpty && !_valid
                ? getLocalText.s(
                    'Use short plain text without links or control characters.',
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (widget.id.requiresVisibleCanonical && _valid)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(_field.text.trim()),
                    Text(
                      widget.canonical,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(getLocalText.s('Cancel')),
      ),
      if (widget.previous != null)
        TextButton(
          key: const ValueKey('studio-label-reset'),
          onPressed: () => Navigator.pop(context, (value: null)),
          child: Text(getLocalText.s('Reset')),
        ),
      FilledButton(
        key: const ValueKey('studio-label-confirm'),
        onPressed: _valid
            ? () => Navigator.pop(context, (value: _field.text.trim()))
            : null,
        child: Text(getLocalText.s('Apply')),
      ),
    ],
  );
}

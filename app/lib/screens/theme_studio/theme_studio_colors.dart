import 'package:flutter/material.dart';

import '../../models/theme_profile.dart';
import '../../services/l10n/locale_controller.dart';
import 'theme_studio_services.dart';

ThemeProfile setStudioVariant(
  ThemeProfile profile,
  StudioVariant variant,
  ThemeVariant value,
) => switch (variant) {
  StudioVariant.light => profile.copyWith(light: value),
  StudioVariant.dark => profile.copyWith(dark: value),
  StudioVariant.amoled => profile.copyWith(amoled: value),
};

ThemeVariant newAmoledVariant(ThemeProfile profile) =>
    ThemeVariant(source: profile.dark.source, seed: profile.dark.seed);

String studioRoleName(String role) => switch (role) {
  'primary' => getLocalText.s('Primary color'),
  'onPrimary' => getLocalText.s('Primary text'),
  'primaryContainer' => getLocalText.s('Primary container'),
  'onPrimaryContainer' => getLocalText.s('Primary container text'),
  'secondary' => getLocalText.s('Secondary color'),
  'onSecondary' => getLocalText.s('Secondary text'),
  'secondaryContainer' => getLocalText.s('Secondary container'),
  'onSecondaryContainer' => getLocalText.s('Secondary container text'),
  'tertiary' => getLocalText.s('Tertiary color'),
  'onTertiary' => getLocalText.s('Tertiary text'),
  'tertiaryContainer' => getLocalText.s('Tertiary container'),
  'onTertiaryContainer' => getLocalText.s('Tertiary container text'),
  'surface' => getLocalText.s('Surface'),
  'surfaceContainerLowest' => getLocalText.s('Lowest surface'),
  'surfaceContainerLow' => getLocalText.s('Low surface'),
  'surfaceContainer' => getLocalText.s('Surface container'),
  'surfaceContainerHigh' => getLocalText.s('High surface'),
  'surfaceContainerHighest' => getLocalText.s('Highest surface'),
  'onSurface' => getLocalText.s('Surface text'),
  'onSurfaceVariant' => getLocalText.s('Secondary surface text'),
  'outline' => getLocalText.s('Outline'),
  _ => role,
};

Color studioSchemeColor(ColorScheme scheme, String role) => switch (role) {
  'primary' => scheme.primary,
  'onPrimary' => scheme.onPrimary,
  'primaryContainer' => scheme.primaryContainer,
  'onPrimaryContainer' => scheme.onPrimaryContainer,
  'secondary' => scheme.secondary,
  'onSecondary' => scheme.onSecondary,
  'secondaryContainer' => scheme.secondaryContainer,
  'onSecondaryContainer' => scheme.onSecondaryContainer,
  'tertiary' => scheme.tertiary,
  'onTertiary' => scheme.onTertiary,
  'tertiaryContainer' => scheme.tertiaryContainer,
  'onTertiaryContainer' => scheme.onTertiaryContainer,
  'surface' => scheme.surface,
  'surfaceContainerLowest' => scheme.surfaceContainerLowest,
  'surfaceContainerLow' => scheme.surfaceContainerLow,
  'surfaceContainer' => scheme.surfaceContainer,
  'surfaceContainerHigh' => scheme.surfaceContainerHigh,
  'surfaceContainerHighest' => scheme.surfaceContainerHighest,
  'onSurface' => scheme.onSurface,
  'onSurfaceVariant' => scheme.onSurfaceVariant,
  'outline' => scheme.outline,
  _ => scheme.surface,
};

Color studioRgb(int rgb) => Color(0xff000000 | rgb);

int? _parseColor(String text) {
  try {
    return ThemeColorRoles.parse(text.trim().toUpperCase(), 'color');
  } on ThemeProfileFormatException {
    return null;
  }
}

class StudioColorSample extends StatelessWidget {
  const StudioColorSample({super.key, required this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerHighest,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: SizedBox.square(
        dimension: 42,
        child: color == null ? const Icon(Icons.help_outline) : null,
      ),
    );
  }
}

Future<int?> showStudioSeedDialog(BuildContext context, int seed) =>
    showDialog<int>(
      context: context,
      builder: (_) => _SeedDialog(seed: seed),
    );

class _SeedDialog extends StatefulWidget {
  const _SeedDialog({required this.seed});
  final int seed;

  @override
  State<_SeedDialog> createState() => _SeedDialogState();
}

class _SeedDialogState extends State<_SeedDialog> {
  late final _field = TextEditingController(
    text: ThemeColorRoles.encode(widget.seed),
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _parseColor(_field.text);
    return AlertDialog(
      scrollable: true,
      title: Text(getLocalText.s('Seed color')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StudioColorSample(color: value == null ? null : studioRgb(value)),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('studio-seed-input'),
            controller: _field,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: getLocalText.s('Color'),
              // l10n-exempt: standard hexadecimal RGB syntax
              hintText: '#RRGGBB',
              errorText: value == null
                  ? getLocalText.s('Enter a valid hexadecimal color.')
                  : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(getLocalText.s('Cancel')),
        ),
        FilledButton(
          key: const ValueKey('studio-seed-confirm'),
          onPressed: value == null ? null : () => Navigator.pop(context, value),
          child: Text(getLocalText.s('Apply')),
        ),
      ],
    );
  }
}

Future<ThemeProfile?> showStudioRoleDialog(
  BuildContext context, {
  required ThemeProfile profile,
  required StudioVariant variant,
  required List<String> roles,
  required ThemeStudioServices services,
}) => showDialog<ThemeProfile>(
  context: context,
  builder: (_) => _RoleDialog(
    profile: profile,
    variant: variant,
    roles: roles,
    services: services,
  ),
);

class _RoleDialog extends StatefulWidget {
  const _RoleDialog({
    required this.profile,
    required this.variant,
    required this.roles,
    required this.services,
  });

  final ThemeProfile profile;
  final StudioVariant variant;
  final List<String> roles;
  final ThemeStudioServices services;

  @override
  State<_RoleDialog> createState() => _RoleDialogState();
}

class _RoleDialogState extends State<_RoleDialog> {
  late final _variant = widget.variant.of(widget.profile);
  late final _scheme = widget.services
      .preview(widget.profile, widget.variant)
      .theme
      .colorScheme;
  late final _fields = {
    for (final role in widget.roles)
      role: TextEditingController(
        text: ThemeColorRoles.encode(
          _variant.roles[role] ??
              (studioSchemeColor(_scheme, role).toARGB32() & 0xffffff),
        ),
      ),
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  bool _locked(String role) =>
      widget.variant == StudioVariant.amoled &&
      (role == 'surface' || role == 'surfaceContainerLowest');

  Map<String, int>? get _values {
    final values = <String, int>{};
    for (final entry in _fields.entries) {
      final rgb = _locked(entry.key) ? 0 : _parseColor(entry.value.text);
      if (rgb == null) return null;
      values[entry.key] = rgb;
    }
    return values;
  }

  ThemeProfile? _candidate({bool reset = false}) {
    final values = _values;
    if (!reset && values == null) return null;
    final overrides = Map<String, int>.of(_variant.roles);
    for (final role in widget.roles) {
      overrides.remove(role);
    }
    if (!reset) overrides.addAll(values!);
    try {
      final candidate = setStudioVariant(
        widget.profile,
        widget.variant,
        _variant.copyWith(roles: overrides),
      );
      return reset || widget.services.preview(candidate, widget.variant).valid
          ? candidate
          : null;
    } on ThemeProfileFormatException {
      return null;
    }
  }

  double? _contrast() {
    final values = _values;
    if (values == null) return null;
    if (widget.roles.length == 2) {
      return ThemeColorRoles.contrast(
        values[widget.roles.first]!,
        values[widget.roles.last]!,
      );
    }
    var minimum = double.infinity;
    for (final bg in ThemeColorRoles.surfaces) {
      for (final fg in ThemeColorRoles.surfaceText) {
        final ratio = ThemeColorRoles.contrast(values[bg]!, values[fg]!);
        if (ratio < minimum) minimum = ratio;
      }
    }
    return minimum;
  }

  void _suggestInk() {
    if (widget.roles.length != 2) return;
    final bg = _parseColor(_fields[widget.roles.first]!.text);
    if (bg == null) return;
    final ink =
        ThemeColorRoles.contrast(bg, 0) >=
            ThemeColorRoles.contrast(bg, 0xffffff)
        ? 0
        : 0xffffff;
    setState(() {
      _fields[widget.roles.last]!.text = ThemeColorRoles.encode(ink);
    });
  }

  @override
  Widget build(BuildContext context) {
    final candidate = _candidate();
    final reset = _candidate(reset: true);
    final ratio = _contrast();
    final color = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.roles.length == 2
            ? studioRoleName(widget.roles.first)
            : getLocalText.s('Surface colors'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.roles.length == 2 && _values != null)
            Material(
              color: studioRgb(_values![widget.roles.first]!),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  getLocalText.s('Sample text'),
                  style: TextStyle(
                    color: studioRgb(_values![widget.roles.last]!),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          for (final role in widget.roles)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  StudioColorSample(
                    color: _parseColor(_fields[role]!.text) == null
                        ? null
                        : studioRgb(_parseColor(_fields[role]!.text)!),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: ValueKey('studio-role-$role'),
                      enabled: !_locked(role),
                      controller: _fields[role],
                      autocorrect: false,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: studioRoleName(role),
                        // l10n-exempt: standard hexadecimal RGB syntax
                        hintText: '#RRGGBB',
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          if (ratio != null)
            Text(
              getLocalText.s('Contrast: %s:1', ratio.toStringAsFixed(2)),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: ratio >= 4.5 ? color.primary : color.error,
              ),
            ),
          Text(
            candidate == null
                ? getLocalText.s(
                    'Colors need at least 4.5:1 contrast. Check all text and surfaces.',
                  )
                : getLocalText.s('Colors pass the readability check.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: candidate == null ? color.error : color.onSurfaceVariant,
            ),
          ),
          if (widget.roles.length == 2)
            TextButton(
              key: const ValueKey('studio-role-suggest'),
              onPressed: _suggestInk,
              child: Text(getLocalText.s('Suggest readable text')),
            ),
          TextButton(
            key: const ValueKey('studio-role-reset'),
            onPressed: reset == null
                ? null
                : () => Navigator.pop(context, reset),
            child: Text(getLocalText.s('Reset colors')),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(getLocalText.s('Cancel')),
        ),
        FilledButton(
          key: const ValueKey('studio-role-confirm'),
          onPressed: candidate == null
              ? null
              : () => Navigator.pop(context, candidate),
          child: Text(getLocalText.s('Apply')),
        ),
      ],
    );
  }
}

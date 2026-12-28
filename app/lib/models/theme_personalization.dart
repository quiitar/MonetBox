import 'theme_appearance.dart';

/// Only decorative navigation labels and explicit aliases of ordinary
/// actions. Native state, consent, permissions, diagnostics, prices, amounts
/// and identity/provider strings are deliberately absent. For an action
/// alias, the UI MUST retain the visible, truthful canonical action text and
/// use its canonical accessibility semantics; the alias is decorative.
enum ThemeLabelId {
  navHome('nav.home', 20),
  navServers('nav.servers', 20),
  navSettings('nav.settings', 20),
  navRoutes('nav.routes', 20),
  serversTabNodes('servers.tabNodes', 32),
  serversTabSources('servers.tabSources', 32),
  settingsAppearance('settings.appearance', 32),
  settingsStudio('settings.studio', 32),
  homeConnectAlias('home.connectAlias', 32, requiresVisibleCanonical: true),
  homeDisconnectAlias(
    'home.disconnectAlias',
    32,
    requiresVisibleCanonical: true,
  ),
  sourceAddAlias('source.addAlias', 32, requiresVisibleCanonical: true),
  sourceRefreshAlias('source.refreshAlias', 32, requiresVisibleCanonical: true);

  const ThemeLabelId(
    this.wireName,
    this.maxCodePoints, {
    this.requiresVisibleCanonical = false,
  });
  final String wireName;
  final int maxCodePoints;
  final bool requiresVisibleCanonical;

  static ThemeLabelId fromWire(String name) => values.firstWhere(
    (id) => id.wireName == name,
    orElse: () =>
        throw const ThemeProfileFormatException('labels: unsupported ID'),
  );
}

enum ThemeLabelLocale { en, ru, zh }

enum ThemeComponentId {
  card,
  routeCard,
  sourceCard,
  nodeRow,
  island,
  sheet,
  dockSurface,
  dockIndicator,
  titlePill,
  snack,
  hero,
}

enum ThemeComponentField {
  shapeFamily,
  cornerRadiusDp,
  seamDp,
  paddingDp,
  gapDp,
  minRowHeightDp,
  idleShape,
  connectedShape,
  cookieLobes,
  cookieAmplitudePermille,
}

enum ThemeMotionGroup { press, nav, hero, sheets, expand, reorder, refresh }

enum ThemeSpatialStyle { spring, settle }

enum ThemeMotionField {
  enabled,
  durationPermille,
  intensityPermille,
  spatialStyle,
}

T? _optionalEnum<T extends Enum>(
  Map<String, Object?> json,
  String key,
  List<T> options,
) =>
    json.containsKey(key) ? ThemeWire.enumValue(json[key], options, key) : null;

int? _optionalInt(Map<String, Object?> json, String key, int lo, int hi) =>
    json.containsKey(key) ? ThemeWire.bounded(json[key], lo, hi, key) : null;

bool _sameMap<K, V>(Map<K, V> a, Map<K, V> b) =>
    a.length == b.length &&
    a.entries.every(
      (entry) => b.containsKey(entry.key) && b[entry.key] == entry.value,
    );

int _mapHash<K, V>(Map<K, V> map) => Object.hashAllUnordered(
  map.entries.map((entry) => Object.hash(entry.key, entry.value)),
);

/// Sparse component preferences; physical target sizes, adaptive layout and
/// canonical state/branding are outside the wire model. Every field is
/// independently resettable. A theme cannot supply arbitrary paths or shapes.
final class ThemeComponentCustomization {
  factory ThemeComponentCustomization({
    ThemeShapeFamily? shapeFamily,
    int? cornerRadiusDp,
    int? seamDp,
    int? paddingDp,
    int? gapDp,
    int? minRowHeightDp,
    ThemeHero? idleShape,
    ThemeHero? connectedShape,
    int? cookieLobes,
    int? cookieAmplitudePermille,
  }) {
    void bound(int? value, int lo, int hi, String name) {
      if (value != null) ThemeWire.bounded(value, lo, hi, name);
    }

    bound(cornerRadiusDp, 12, 32, 'cornerRadiusDp');
    bound(seamDp, 4, 12, 'seamDp');
    bound(paddingDp, 8, 24, 'paddingDp');
    bound(gapDp, 2, 16, 'gapDp');
    bound(minRowHeightDp, 48, 72, 'minRowHeightDp');
    bound(cookieLobes, 6, 10, 'cookieLobes');
    bound(cookieAmplitudePermille, 30, 60, 'cookieAmplitudePermille');
    return ThemeComponentCustomization._(
      shapeFamily,
      cornerRadiusDp,
      seamDp,
      paddingDp,
      gapDp,
      minRowHeightDp,
      idleShape,
      connectedShape,
      cookieLobes,
      cookieAmplitudePermille,
    );
  }
  const ThemeComponentCustomization._(
    this.shapeFamily,
    this.cornerRadiusDp,
    this.seamDp,
    this.paddingDp,
    this.gapDp,
    this.minRowHeightDp,
    this.idleShape,
    this.connectedShape,
    this.cookieLobes,
    this.cookieAmplitudePermille,
  );

  final ThemeShapeFamily? shapeFamily;
  final int? cornerRadiusDp;
  final int? seamDp;
  final int? paddingDp;
  final int? gapDp;
  final int? minRowHeightDp;
  final ThemeHero? idleShape;
  final ThemeHero? connectedShape;
  final int? cookieLobes;
  final int? cookieAmplitudePermille;

  /// Exposes exact per-component field support to the Studio editor; avoid
  /// presenting sliders whose value does not control that component.
  static Set<ThemeComponentField> fieldsFor(ThemeComponentId id) {
    const standard = {
      ThemeComponentField.shapeFamily,
      ThemeComponentField.cornerRadiusDp,
      ThemeComponentField.paddingDp,
      ThemeComponentField.gapDp,
    };
    return switch (id) {
      ThemeComponentId.card ||
      ThemeComponentId.routeCard ||
      ThemeComponentId.sourceCard ||
      ThemeComponentId.sheet ||
      ThemeComponentId.dockSurface ||
      ThemeComponentId.titlePill ||
      ThemeComponentId.snack => standard,
      ThemeComponentId.nodeRow => const {
        ...standard,
        ThemeComponentField.minRowHeightDp,
      },
      ThemeComponentId.island => const {
        ...standard,
        ThemeComponentField.seamDp,
        ThemeComponentField.minRowHeightDp,
      },
      // The station indicator has a bounded corner radius. Title pill radius is
      // applied only to its multiline form; single line always stays a pill.
      ThemeComponentId.dockIndicator => const {
        ThemeComponentField.cornerRadiusDp,
      },
      ThemeComponentId.hero => const {
        ThemeComponentField.idleShape,
        ThemeComponentField.connectedShape,
        ThemeComponentField.cookieLobes,
        ThemeComponentField.cookieAmplitudePermille,
        ThemeComponentField.gapDp,
      },
    };
  }

  void _validateFor(ThemeComponentId id) {
    final keys = fieldsFor(id).map((field) => field.name).toSet();
    final json = toJson();
    ThemeWire.require(
      json.isNotEmpty && json.keys.every(keys.contains),
      'components: unsupported or empty override',
    );
    final radius = cornerRadiusDp;
    if (radius != null) {
      if (id == ThemeComponentId.dockIndicator) {
        ThemeWire.bounded(radius, 12, 16, 'dockIndicator cornerRadiusDp');
      } else {
        ThemeWire.bounded(radius, 16, 32, 'cornerRadiusDp');
      }
    }
  }

  factory ThemeComponentCustomization.fromJson(
    ThemeComponentId id,
    Map<String, Object?> json,
  ) {
    ThemeWire.keys(
      json,
      const {},
      optional: fieldsFor(id).map((field) => field.name).toSet(),
      field: 'component',
    );
    final result = ThemeComponentCustomization(
      shapeFamily: _optionalEnum(json, 'shapeFamily', ThemeShapeFamily.values),
      cornerRadiusDp: _optionalInt(json, 'cornerRadiusDp', 12, 32),
      seamDp: _optionalInt(json, 'seamDp', 4, 12),
      paddingDp: _optionalInt(json, 'paddingDp', 8, 24),
      gapDp: _optionalInt(json, 'gapDp', 2, 16),
      minRowHeightDp: _optionalInt(json, 'minRowHeightDp', 48, 72),
      idleShape: _optionalEnum(json, 'idleShape', ThemeHero.values),
      connectedShape: _optionalEnum(json, 'connectedShape', ThemeHero.values),
      cookieLobes: _optionalInt(json, 'cookieLobes', 6, 10),
      cookieAmplitudePermille: _optionalInt(
        json,
        'cookieAmplitudePermille',
        30,
        60,
      ),
    );
    result._validateFor(id);
    return result;
  }

  bool get isEmpty => toJson().isEmpty;
  Map<String, Object?> toJson() => {
    if (shapeFamily != null) 'shapeFamily': shapeFamily!.name,
    if (cornerRadiusDp != null) 'cornerRadiusDp': cornerRadiusDp,
    if (seamDp != null) 'seamDp': seamDp,
    if (paddingDp != null) 'paddingDp': paddingDp,
    if (gapDp != null) 'gapDp': gapDp,
    if (minRowHeightDp != null) 'minRowHeightDp': minRowHeightDp,
    if (idleShape != null) 'idleShape': idleShape!.name,
    if (connectedShape != null) 'connectedShape': connectedShape!.name,
    if (cookieLobes != null) 'cookieLobes': cookieLobes,
    if (cookieAmplitudePermille != null)
      'cookieAmplitudePermille': cookieAmplitudePermille,
  };
  @override
  bool operator ==(Object other) =>
      other is ThemeComponentCustomization &&
      _sameMap(toJson(), other.toJson());
  @override
  int get hashCode => _mapHash(toJson());
}

/// Bounded relative weights for existing motion tokens. A lower duration
/// multiplier is faster. Intensity cannot increase the base maximum. Native
/// interactions, accessibility flags, truthful statuses and color contrast
/// are not configurable; UI must enforce global off/subtle and absolute
/// motion budgets before running any local override.
final class ThemeMotionCustomization {
  factory ThemeMotionCustomization({
    bool? enabled,
    int? durationPermille,
    int? intensityPermille,
    ThemeSpatialStyle? spatialStyle,
  }) {
    if (durationPermille != null) {
      ThemeWire.bounded(durationPermille, 750, 1250, 'durationPermille');
    }
    if (intensityPermille != null) {
      ThemeWire.bounded(intensityPermille, 0, 1000, 'intensityPermille');
    }
    return ThemeMotionCustomization._(
      enabled,
      durationPermille,
      intensityPermille,
      spatialStyle,
    );
  }
  const ThemeMotionCustomization._(
    this.enabled,
    this.durationPermille,
    this.intensityPermille,
    this.spatialStyle,
  );
  final bool? enabled;
  final int? durationPermille;
  final int? intensityPermille;
  final ThemeSpatialStyle? spatialStyle;

  static Set<ThemeMotionField> fieldsFor(ThemeMotionGroup id) =>
      id == ThemeMotionGroup.refresh
      ? const {
          ThemeMotionField.enabled,
          ThemeMotionField.durationPermille,
          ThemeMotionField.intensityPermille,
        }
      : ThemeMotionField.values.toSet();

  void _validateFor(ThemeMotionGroup id) {
    final json = toJson();
    ThemeWire.require(
      json.isNotEmpty &&
          json.keys.every(fieldsFor(id).map((value) => value.name).contains),
      'motion: unsupported or empty override',
    );
  }

  factory ThemeMotionCustomization.fromJson(
    ThemeMotionGroup id,
    Map<String, Object?> json,
  ) {
    ThemeWire.keys(
      json,
      const {},
      optional: fieldsFor(id).map((value) => value.name).toSet(),
      field: 'motion override',
    );
    final Object? enabled = json['enabled'];
    if (json.containsKey('enabled')) {
      ThemeWire.require(enabled is bool, 'enabled: expected boolean');
    }
    final result = ThemeMotionCustomization(
      enabled: enabled as bool?,
      durationPermille: _optionalInt(json, 'durationPermille', 750, 1250),
      intensityPermille: _optionalInt(json, 'intensityPermille', 0, 1000),
      spatialStyle: _optionalEnum(
        json,
        'spatialStyle',
        ThemeSpatialStyle.values,
      ),
    );
    result._validateFor(id);
    return result;
  }

  bool get isEmpty => toJson().isEmpty;
  Map<String, Object?> toJson() => {
    if (enabled != null) 'enabled': enabled,
    if (durationPermille != null) 'durationPermille': durationPermille,
    if (intensityPermille != null) 'intensityPermille': intensityPermille,
    if (spatialStyle != null) 'spatialStyle': spatialStyle!.name,
  };
  @override
  bool operator ==(Object other) =>
      other is ThemeMotionCustomization &&
      enabled == other.enabled &&
      durationPermille == other.durationPermille &&
      intensityPermille == other.intensityPermille &&
      spatialStyle == other.spatialStyle;
  @override
  int get hashCode =>
      Object.hash(enabled, durationPermille, intensityPermille, spatialStyle);
}

/// Version-2-only sparse personalization. The default is empty and has no
/// effect on the default or v1 profile format. All nested maps are immutable.
final class ThemePersonalization {
  factory ThemePersonalization({
    Map<ThemeLabelId, Map<ThemeLabelLocale, String>> labels = const {},
    Map<ThemeComponentId, ThemeComponentCustomization> components = const {},
    Map<ThemeMotionGroup, ThemeMotionCustomization> motion = const {},
  }) {
    final labelCopy = <ThemeLabelId, Map<ThemeLabelLocale, String>>{};
    for (final entry in labels.entries) {
      ThemeWire.require(entry.value.isNotEmpty, 'labels: empty override');
      for (final value in entry.value.values) {
        ThemeWire.plainText(
          value,
          maxCodePoints: entry.key.maxCodePoints,
          field: 'label',
        );
      }
      labelCopy[entry.key] = Map.unmodifiable(entry.value);
    }
    for (final entry in components.entries) {
      entry.value._validateFor(entry.key);
    }
    for (final entry in motion.entries) {
      entry.value._validateFor(entry.key);
    }
    return ThemePersonalization._(
      Map.unmodifiable(labelCopy),
      Map.unmodifiable(components),
      Map.unmodifiable(motion),
    );
  }
  const ThemePersonalization._(this.labels, this.components, this.motion);
  static const empty = ThemePersonalization._({}, {}, {});
  final Map<ThemeLabelId, Map<ThemeLabelLocale, String>> labels;
  final Map<ThemeComponentId, ThemeComponentCustomization> components;
  final Map<ThemeMotionGroup, ThemeMotionCustomization> motion;
  bool get isEmpty => labels.isEmpty && components.isEmpty && motion.isEmpty;

  factory ThemePersonalization.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'labels',
      'components',
      'motion',
    }, field: 'personalization');
    final labels = <ThemeLabelId, Map<ThemeLabelLocale, String>>{};
    for (final entry in ThemeWire.object(json['labels'], 'labels').entries) {
      final id = ThemeLabelId.fromWire(entry.key);
      labels[id] = {
        for (final locale in ThemeWire.object(
          entry.value,
          'localized labels',
        ).entries)
          ThemeWire.enumValue(
            locale.key,
            ThemeLabelLocale.values,
            'label locale',
          ): ThemeWire.string(
            locale.value,
            'label',
          ),
      };
    }
    final components = <ThemeComponentId, ThemeComponentCustomization>{};
    for (final entry in ThemeWire.object(
      json['components'],
      'components',
    ).entries) {
      final id = ThemeWire.enumValue(
        entry.key,
        ThemeComponentId.values,
        'component ID',
      );
      components[id] = ThemeComponentCustomization.fromJson(
        id,
        ThemeWire.object(entry.value, 'component override'),
      );
    }
    final motion = <ThemeMotionGroup, ThemeMotionCustomization>{};
    for (final entry in ThemeWire.object(json['motion'], 'motion').entries) {
      final id = ThemeWire.enumValue(
        entry.key,
        ThemeMotionGroup.values,
        'motion ID',
      );
      motion[id] = ThemeMotionCustomization.fromJson(
        id,
        ThemeWire.object(entry.value, 'motion override'),
      );
    }
    return ThemePersonalization(
      labels: labels,
      components: components,
      motion: motion,
    );
  }

  Map<String, Object?> toJson() => {
    'labels': {
      for (final entry in labels.entries)
        entry.key.wireName: {
          for (final locale in entry.value.entries)
            locale.key.name: locale.value,
        },
    },
    'components': {
      for (final entry in components.entries)
        entry.key.name: entry.value.toJson(),
    },
    'motion': {
      for (final entry in motion.entries) entry.key.name: entry.value.toJson(),
    },
  };

  /// Missing locale => null, so the UI must use its canonical *current*
  /// localized string, not a foreign-language override. Never use a supplied
  /// alias as the canonical semantic action label.
  String? labelOverride(ThemeLabelId id, ThemeLabelLocale locale) =>
      labels[id]?[locale];

  ThemePersonalization withLabel(
    ThemeLabelId id,
    ThemeLabelLocale locale,
    String? value,
  ) {
    final next = Map<ThemeLabelId, Map<ThemeLabelLocale, String>>.of(labels);
    final translations = Map<ThemeLabelLocale, String>.of(next[id] ?? {});
    if (value == null) {
      translations.remove(locale);
    } else {
      translations[locale] = value;
    }
    if (translations.isEmpty) {
      next.remove(id);
    } else {
      next[id] = translations;
    }
    return ThemePersonalization(
      labels: next,
      components: components,
      motion: motion,
    );
  }

  ThemePersonalization withComponent(
    ThemeComponentId id,
    ThemeComponentCustomization? value,
  ) {
    final next = Map<ThemeComponentId, ThemeComponentCustomization>.of(
      components,
    );
    if (value == null || value.isEmpty) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    return ThemePersonalization(
      labels: labels,
      components: next,
      motion: motion,
    );
  }

  ThemePersonalization withMotion(
    ThemeMotionGroup id,
    ThemeMotionCustomization? value,
  ) {
    final next = Map<ThemeMotionGroup, ThemeMotionCustomization>.of(motion);
    if (value == null || value.isEmpty) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    return ThemePersonalization(
      labels: labels,
      components: components,
      motion: next,
    );
  }

  ThemePersonalization resetComponentField(
    ThemeComponentId id,
    ThemeComponentField field,
  ) {
    final json = components[id]?.toJson();
    if (json == null || !json.containsKey(field.name)) return this;
    json.remove(field.name);
    return withComponent(
      id,
      json.isEmpty ? null : ThemeComponentCustomization.fromJson(id, json),
    );
  }

  ThemePersonalization resetMotionField(
    ThemeMotionGroup id,
    ThemeMotionField field,
  ) {
    final json = motion[id]?.toJson();
    if (json == null || !json.containsKey(field.name)) return this;
    json.remove(field.name);
    return withMotion(
      id,
      json.isEmpty ? null : ThemeMotionCustomization.fromJson(id, json),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemePersonalization &&
      labels.length == other.labels.length &&
      labels.entries.every(
        (entry) =>
            other.labels.containsKey(entry.key) &&
            _sameMap(entry.value, other.labels[entry.key]!),
      ) &&
      _sameMap(components, other.components) &&
      _sameMap(motion, other.motion);
  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      labels.entries.map(
        (entry) => Object.hash(entry.key, _mapHash(entry.value)),
      ),
    ),
    _mapHash(components),
    _mapHash(motion),
  );
}

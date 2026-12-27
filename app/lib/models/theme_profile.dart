import 'dart:math' as math;

import 'theme_appearance.dart';
import 'theme_feedback.dart';
import 'theme_personalization.dart';

export 'theme_appearance.dart';
export 'theme_feedback.dart';
export 'theme_personalization.dart';

enum ThemeColorSource { seed, device }

/// Preview-v1 allows only opaque packed RGB integers (0xRRGGBB) in memory.
/// On the wire, their unique representation is uppercase #RRGGBB.
abstract final class ThemeColorRoles {
  static const pairs = <(String, String)>[
    ('primary', 'onPrimary'),
    ('primaryContainer', 'onPrimaryContainer'),
    ('secondary', 'onSecondary'),
    ('secondaryContainer', 'onSecondaryContainer'),
    ('tertiary', 'onTertiary'),
    ('tertiaryContainer', 'onTertiaryContainer'),
  ];
  static const surfaces = [
    'surface',
    'surfaceContainerLowest',
    'surfaceContainerLow',
    'surfaceContainer',
    'surfaceContainerHigh',
    'surfaceContainerHighest',
  ];
  static const surfaceText = ['onSurface', 'onSurfaceVariant', 'outline'];
  static final allowed = Set<String>.unmodifiable({
    for (final (background, ink) in pairs) ...[background, ink],
    ...surfaces,
    ...surfaceText,
  });
  static final _wireColor = RegExp(r'^#[0-9A-F]{6}$');

  static int parse(Object? raw, String field) {
    ThemeWire.require(
      raw is String && raw.length == 7 && _wireColor.hasMatch(raw),
      '$field: expected opaque #RRGGBB',
    );
    return int.parse((raw as String).substring(1), radix: 16);
  }

  static String encode(int rgb) {
    ThemeWire.bounded(rgb, 0, 0xffffff, 'color');
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static double _luminance(int rgb) {
    double linear(int shift) {
      final n = ((rgb >> shift) & 255) / 255.0;
      return n <= .04045
          ? n / 12.92
          : math.pow((n + .055) / 1.055, 2.4).toDouble();
    }

    return .2126 * linear(16) + .7152 * linear(8) + .0722 * linear(0);
  }

  static double contrast(int a, int b) {
    final first = _luminance(a);
    final second = _luminance(b);
    return (math.max(first, second) + .05) / (math.min(first, second) + .05);
  }

  static void validate(Map<String, int> roles) {
    ThemeWire.require(
      roles.keys.every(allowed.contains),
      'roles: unknown field',
    );
    for (final value in roles.values) {
      ThemeWire.bounded(value, 0, 0xffffff, 'role color');
    }
    for (final (bg, ink) in pairs) {
      final background = roles[bg];
      final foreground = roles[ink];
      ThemeWire.require(
        (background == null) == (foreground == null),
        'roles: incomplete pair',
      );
      if (background != null && foreground != null) {
        ThemeWire.require(
          contrast(background, foreground) >= 4.5,
          'roles: pair contrast below 4.5',
        );
      }
    }
    const allSurfaces = [...surfaces, ...surfaceText];
    if (allSurfaces.any(roles.containsKey)) {
      ThemeWire.require(
        allSurfaces.every(roles.containsKey),
        'roles: incomplete surface group',
      );
      for (final surface in surfaces) {
        for (final fg in [...surfaceText, 'primary', 'secondary', 'tertiary']) {
          final ink = roles[fg];
          if (ink != null) {
            ThemeWire.require(
              contrast(roles[surface]!, ink) >= 4.5,
              'roles: supplied surface contrast below 4.5',
            );
          }
        }
      }
    }
  }
}

/// A bounded *descriptor*, not proof that its payload is a PNG or matches its
/// digest. The independent portable-media codec must verify decoded bytes,
/// canonical base64/PNG, dimensions, SHA256 and limits before storing/applying.
final class ThemeBackground {
  factory ThemeBackground({
    required String mimeType,
    required int bytes,
    required String sha256,
    required int width,
    required int height,
    required String data,
  }) {
    ThemeWire.require(mimeType == 'image/png', 'background: PNG only');
    ThemeWire.bounded(bytes, 1, maxBytes, 'background bytes');
    ThemeWire.bounded(width, 1, maxSide, 'background width');
    ThemeWire.bounded(height, 1, maxSide, 'background height');
    ThemeWire.require(
      width * height <= maxPixels,
      'background: too many pixels',
    );
    ThemeWire.require(
      sha256.length == 64 && _digest.hasMatch(sha256),
      'background: invalid digest',
    );
    final encodedLength = 4 * ((bytes + 2) ~/ 3);
    ThemeWire.require(
      data.length == encodedLength &&
          _base64.firstMatch(data)?.end == data.length,
      'background: invalid encoded length or alphabet',
    );
    final padding = (3 - bytes % 3) % 3;
    ThemeWire.require(
      padding == 0
          ? !data.endsWith('=')
          : padding == 1
          ? data.endsWith('=') && !data.endsWith('==')
          : data.endsWith('=='),
      'background: incorrect base64 padding',
    );
    return ThemeBackground._(mimeType, bytes, sha256, width, height, data);
  }

  const ThemeBackground._(
    this.mimeType,
    this.bytes,
    this.sha256,
    this.width,
    this.height,
    this.data,
  );

  static const maxBytes = 512 * 1024;
  static const maxSide = 1600;
  static const maxPixels = 1500000;
  static final _digest = RegExp(r'^[0-9a-f]{64}$');
  static final _base64 = RegExp(r'^[A-Za-z0-9+/]+={0,2}$');

  final String mimeType;
  final int bytes;
  final String sha256;
  final int width;
  final int height;
  final String data;

  factory ThemeBackground.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'mimeType',
      'bytes',
      'sha256',
      'width',
      'height',
      'data',
    }, field: 'background');
    return ThemeBackground(
      mimeType: ThemeWire.string(json['mimeType'], 'mimeType'),
      bytes: ThemeWire.bounded(json['bytes'], 1, maxBytes, 'background bytes'),
      sha256: ThemeWire.string(json['sha256'], 'sha256'),
      width: ThemeWire.bounded(json['width'], 1, maxSide, 'background width'),
      height: ThemeWire.bounded(
        json['height'],
        1,
        maxSide,
        'background height',
      ),
      data: ThemeWire.string(json['data'], 'background data'),
    );
  }

  Map<String, Object?> toJson() => {
    'mimeType': mimeType,
    'bytes': bytes,
    'sha256': sha256,
    'width': width,
    'height': height,
    'data': data,
  };
  @override
  bool operator ==(Object other) =>
      other is ThemeBackground &&
      mimeType == other.mimeType &&
      bytes == other.bytes &&
      sha256 == other.sha256 &&
      width == other.width &&
      height == other.height &&
      data == other.data;
  @override
  int get hashCode => Object.hash(mimeType, bytes, sha256, width, height, data);
}

final class ThemeVariant {
  factory ThemeVariant({
    required ThemeColorSource source,
    required int seed,
    Map<String, int> roles = const {},
    ThemeBackground? background,
  }) {
    ThemeWire.bounded(seed, 0, 0xffffff, 'seed');
    final immutable = Map<String, int>.unmodifiable(roles);
    ThemeWire.require(
      source == ThemeColorSource.seed || immutable.isEmpty,
      'roles: overrides require seed source',
    );
    ThemeColorRoles.validate(immutable);
    return ThemeVariant._(source, seed, immutable, background);
  }

  const ThemeVariant._(this.source, this.seed, this.roles, this.background);
  final ThemeColorSource source;
  final int seed;
  final Map<String, int> roles;
  final ThemeBackground? background;

  factory ThemeVariant.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(
      json,
      const {'source', 'seed'},
      optional: const {'roles', 'background'},
      field: 'variant',
    );
    final roles = <String, int>{};
    if (json.containsKey('roles')) {
      final raw = ThemeWire.object(json['roles'], 'roles');
      ThemeWire.require(raw.isNotEmpty, 'roles: empty override');
      for (final entry in raw.entries) {
        roles[entry.key] = ThemeColorRoles.parse(entry.value, 'role color');
      }
    }
    return ThemeVariant(
      source: ThemeWire.enumValue(
        json['source'],
        ThemeColorSource.values,
        'source',
      ),
      seed: ThemeColorRoles.parse(json['seed'], 'seed'),
      roles: roles,
      background: json.containsKey('background')
          ? ThemeBackground.fromJson(
              ThemeWire.object(json['background'], 'background'),
            )
          : null,
    );
  }

  Map<String, Object?> toJson() => {
    'source': source.name,
    'seed': ThemeColorRoles.encode(seed),
    if (roles.isNotEmpty)
      'roles': roles.map(
        (key, rgb) => MapEntry(key, ThemeColorRoles.encode(rgb)),
      ),
    if (background != null) 'background': background!.toJson(),
  };
  ThemeVariant copyWith({
    ThemeColorSource? source,
    int? seed,
    Map<String, int>? roles,
    ThemeBackground? background,
    bool clearBackground = false,
  }) => ThemeVariant(
    source: source ?? this.source,
    seed: seed ?? this.seed,
    roles: roles ?? this.roles,
    background: clearBackground ? null : background ?? this.background,
  );
  @override
  bool operator ==(Object other) =>
      other is ThemeVariant &&
      source == other.source &&
      seed == other.seed &&
      background == other.background &&
      roles.length == other.roles.length &&
      roles.entries.every((entry) => other.roles[entry.key] == entry.value);
  @override
  int get hashCode => Object.hash(
    source,
    seed,
    background,
    Object.hashAllUnordered(
      roles.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// A portable profile contains no account, workspace or local profile ID.
/// Structural parsing may be used by an editor on trusted data, but import of
/// untrusted bytes must first pass the strict lexical and media codec.
final class ThemeProfile {
  factory ThemeProfile({
    required String name,
    required ThemeAppearance appearance,
    required ThemeVariant light,
    required ThemeVariant dark,
    ThemeVariant? amoled,
    ThemePersonalization personalization = ThemePersonalization.empty,
    ThemeFeedback feedback = ThemeFeedback.empty,
    int? wireSchemaVersion,
  }) {
    ThemeWire.plainText(name, maxCodePoints: 64, field: 'name');
    final version =
        wireSchemaVersion ??
        (!feedback.isEmpty
            ? feedbackSchemaVersion
            : personalization.isEmpty
            ? schemaVersion
            : personalizedSchemaVersion);
    ThemeWire.bounded(
      version,
      schemaVersion,
      feedbackSchemaVersion,
      'schemaVersion',
    );
    ThemeWire.require(
      version >= personalizedSchemaVersion || personalization.isEmpty,
      'theme: personalization requires schema v2+',
    );
    ThemeWire.require(
      version == feedbackSchemaVersion || feedback.isEmpty,
      'theme: feedback requires schema v3',
    );
    if (amoled != null) {
      ThemeWire.require(amoled.background == null, 'AMOLED: no wallpaper');
      if (amoled.roles.containsKey('surface')) {
        ThemeWire.require(
          amoled.roles['surface'] == 0 &&
              amoled.roles['surfaceContainerLowest'] == 0,
          'AMOLED: surface and lowest must be true black',
        );
      }
    }
    ThemeWire.require(
      (light.background?.bytes ?? 0) + (dark.background?.bytes ?? 0) <=
          maxTotalMediaBytes,
      'theme: too many background bytes',
    );
    return ThemeProfile._(
      name,
      appearance,
      light,
      dark,
      amoled,
      personalization,
      feedback,
      version,
    );
  }
  const ThemeProfile._(
    this.name,
    this.appearance,
    this.light,
    this.dark,
    this.amoled,
    this.personalization,
    this.feedback,
    this.wireSchemaVersion,
  );

  static const format = 'monetbox.theme';

  /// Original public preview catalog wire contract remains pinned to v1.
  static const schemaVersion = 1;
  static const personalizedSchemaVersion = 2;
  static const feedbackSchemaVersion = 3;

  /// Preserve the exact v1/v2 envelope bound.
  static const maxManifestBytes = 1600000;

  /// Separate v3 envelope; the strict portable codec must choose by version.
  static const maxFeedbackManifestBytes = 4 * 1024 * 1024;
  static const maxTotalMediaBytes = 1024 * 1024;
  final String name;
  final ThemeAppearance appearance;
  final ThemeVariant light;
  final ThemeVariant dark;
  final ThemeVariant? amoled;
  final ThemePersonalization personalization;
  final ThemeFeedback feedback;
  final int wireSchemaVersion;

  factory ThemeProfile.fromJson(Map<String, Object?> json) {
    ThemeWire.require(json['format'] == format, 'theme: wrong format');
    final version = ThemeWire.bounded(
      json['schemaVersion'],
      schemaVersion,
      feedbackSchemaVersion,
      'schemaVersion',
    );
    ThemeWire.keys(json, {
      'format',
      'schemaVersion',
      'name',
      'appearance',
      'variants',
      if (version >= personalizedSchemaVersion) 'personalization',
      if (version == feedbackSchemaVersion) 'feedback',
    }, field: 'theme');
    final variants = ThemeWire.object(json['variants'], 'variants');
    ThemeWire.keys(
      variants,
      const {'light', 'dark'},
      optional: const {'amoled'},
      field: 'variants',
    );
    return ThemeProfile(
      name: ThemeWire.string(json['name'], 'name'),
      appearance: ThemeAppearance.fromJson(
        ThemeWire.object(json['appearance'], 'appearance'),
      ),
      light: ThemeVariant.fromJson(
        ThemeWire.object(variants['light'], 'light'),
      ),
      dark: ThemeVariant.fromJson(ThemeWire.object(variants['dark'], 'dark')),
      amoled: variants.containsKey('amoled')
          ? ThemeVariant.fromJson(
              ThemeWire.object(variants['amoled'], 'amoled'),
            )
          : null,
      personalization: version >= personalizedSchemaVersion
          ? ThemePersonalization.fromJson(
              ThemeWire.object(json['personalization'], 'personalization'),
            )
          : ThemePersonalization.empty,
      feedback: version == feedbackSchemaVersion
          ? ThemeFeedback.fromJson(
              ThemeWire.object(json['feedback'], 'feedback'),
            )
          : ThemeFeedback.empty,
      wireSchemaVersion: version,
    );
  }
  Map<String, Object?> toJson() => {
    'format': format,
    'schemaVersion': wireSchemaVersion,
    'name': name,
    'appearance': appearance.toJson(),
    'variants': {
      'light': light.toJson(),
      'dark': dark.toJson(),
      if (amoled != null) 'amoled': amoled!.toJson(),
    },
    if (wireSchemaVersion >= personalizedSchemaVersion)
      'personalization': personalization.toJson(),
    if (wireSchemaVersion == feedbackSchemaVersion)
      'feedback': feedback.toJson(),
  };
  ThemeProfile copyWith({
    String? name,
    ThemeAppearance? appearance,
    ThemeVariant? light,
    ThemeVariant? dark,
    ThemeVariant? amoled,
    bool clearAmoled = false,
    ThemePersonalization? personalization,
    ThemeFeedback? feedback,
  }) => ThemeProfile(
    name: name ?? this.name,
    appearance: appearance ?? this.appearance,
    light: light ?? this.light,
    dark: dark ?? this.dark,
    amoled: clearAmoled ? null : amoled ?? this.amoled,
    personalization: personalization ?? this.personalization,
    feedback: feedback ?? this.feedback,
    wireSchemaVersion: math.max(
      wireSchemaVersion,
      !(feedback ?? this.feedback).isEmpty
          ? feedbackSchemaVersion
          : (personalization ?? this.personalization).isEmpty
          ? schemaVersion
          : personalizedSchemaVersion,
    ),
  );

  /// Explicit compatibility export only. A customized profile cannot silently
  /// lose its labels, geometry, motion or feedback when exported to v1.
  ThemeProfile exportLegacyV1({
    required bool acceptPersonalizationLoss,
    bool acceptFeedbackLoss = false,
  }) {
    ThemeWire.require(
      personalization.isEmpty || acceptPersonalizationLoss,
      'theme: v1 export would lose personalization',
    );
    ThemeWire.require(
      feedback.isEmpty || acceptFeedbackLoss,
      'theme: v1 export would lose feedback',
    );
    return ThemeProfile(
      name: name,
      appearance: appearance,
      light: light,
      dark: dark,
      amoled: amoled,
      wireSchemaVersion: schemaVersion,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeProfile &&
      name == other.name &&
      appearance == other.appearance &&
      light == other.light &&
      dark == other.dark &&
      amoled == other.amoled &&
      personalization == other.personalization &&
      feedback == other.feedback &&
      wireSchemaVersion == other.wireSchemaVersion;
  @override
  int get hashCode => Object.hash(
    name,
    appearance,
    light,
    dark,
    amoled,
    personalization,
    feedback,
    wireSchemaVersion,
  );
}

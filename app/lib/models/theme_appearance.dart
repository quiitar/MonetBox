/// Strict, purely declarative appearance choices shared by the portable
/// profile model, the Studio editor and Flutter's eventual theme extension.
/// No Flutter imports or persistence side effects.
enum ThemeShapeFamily { rounded, soft, expressive }

enum ThemeDensity { compact, comfortable, spacious }

enum ThemeDock { mattePill, compactIndicator }

enum ThemeHero { cookie, squircle, rounded }

enum ThemeFont { system, onest }

enum ThemeEmphasis { normal, strong }

enum ThemeMotion { normal, subtle, off }

/// Never retain the original JSON or an untrusted value in error messages.
class ThemeProfileFormatException extends FormatException {
  const ThemeProfileFormatException(super.message);
}

/// Helpers for the structural layer of the preview-v1 wire contract. Raw
/// UTF-8/duplicate keys/number tokens/NFC and PNG integrity are checked by the
/// separate bounded portable codec, not by Map-based model construction.
abstract final class ThemeWire {
  static void require(bool allowed, String message) {
    if (!allowed) throw ThemeProfileFormatException(message);
  }

  static Map<String, Object?> object(Object? value, String field) {
    require(
      value is Map && value.keys.every((key) => key is String),
      '$field: expected object',
    );
    return Map<String, Object?>.from(value as Map);
  }

  static void keys(
    Map<String, Object?> map,
    Set<String> required, {
    Set<String> optional = const {},
    required String field,
  }) {
    require(
      map.keys.toSet().containsAll(required) &&
          map.keys.every(
            (key) => required.contains(key) || optional.contains(key),
          ),
      '$field: missing or unknown field',
    );
  }

  static int bounded(Object? value, int lo, int hi, String field) {
    require(
      value is int && value >= lo && value <= hi,
      '$field: invalid integer',
    );
    return value as int;
  }

  static String string(Object? value, String field) {
    require(value is String, '$field: expected text');
    return value as String;
  }

  /// Structural text guard. The raw portable codec additionally checks
  /// exact NFC and the complete Unicode category table, before any apply.
  static void plainText(
    String value, {
    required int maxCodePoints,
    required String field,
  }) {
    require(
      value.isNotEmpty &&
          value.length <= maxCodePoints * 2 &&
          value.runes.length <= maxCodePoints &&
          value.trim() == value &&
          !value.runes.any(
            (n) =>
                n <= 0x1f ||
                (n >= 0x7f && n <= 0x9f) ||
                n == 0x2028 ||
                n == 0x2029 ||
                n == 0x200e ||
                n == 0x200f ||
                (n >= 0x202a && n <= 0x202e) ||
                (n >= 0x2060 && n <= 0x206f) ||
                (n >= 0xd800 && n <= 0xdfff) ||
                n == 0xfeff,
          ) &&
          !const [
            ':/',
            'www.',
            '/',
            '\\',
            '<',
            '>',
            '@',
          ].any((part) => value.toLowerCase().contains(part)),
      '$field: invalid plain text',
    );
  }

  static T enumValue<T extends Enum>(
    Object? raw,
    List<T> values,
    String field,
  ) {
    for (final value in values) {
      if (raw == value.name) return value;
    }
    throw ThemeProfileFormatException('$field: unsupported value');
  }
}

/// All eleven required portable-v1 fields. The public factory rejects
/// out-of-range input rather than silently changing a user's choices.
final class ThemeAppearance {
  factory ThemeAppearance({
    required ThemeShapeFamily shapeFamily,
    required int cornerRadiusDp,
    required ThemeDensity density,
    required int spacingDp,
    required ThemeDock dock,
    required ThemeHero hero,
    required ThemeFont font,
    required ThemeEmphasis emphasis,
    required ThemeMotion motion,
    required int cardOpacityPermille,
    required int backdropOpacityPermille,
  }) {
    ThemeWire.bounded(cornerRadiusDp, 16, 32, 'cornerRadiusDp');
    ThemeWire.bounded(spacingDp, 8, 24, 'spacingDp');
    ThemeWire.bounded(cardOpacityPermille, 900, 1000, 'cardOpacityPermille');
    ThemeWire.bounded(
      backdropOpacityPermille,
      0,
      180,
      'backdropOpacityPermille',
    );
    return ThemeAppearance._(
      shapeFamily,
      cornerRadiusDp,
      density,
      spacingDp,
      dock,
      hero,
      font,
      emphasis,
      motion,
      cardOpacityPermille,
      backdropOpacityPermille,
    );
  }

  const ThemeAppearance._(
    this.shapeFamily,
    this.cornerRadiusDp,
    this.density,
    this.spacingDp,
    this.dock,
    this.hero,
    this.font,
    this.emphasis,
    this.motion,
    this.cardOpacityPermille,
    this.backdropOpacityPermille,
  );

  /// Geometry and motion baseline only. Does not select a palette, brightness
  /// or replace any existing user's appearance settings.
  static const legacy = ThemeAppearance._(
    ThemeShapeFamily.expressive,
    28,
    ThemeDensity.comfortable,
    12,
    ThemeDock.mattePill,
    ThemeHero.cookie,
    ThemeFont.onest,
    ThemeEmphasis.normal,
    ThemeMotion.normal,
    1000,
    0,
  );

  final ThemeShapeFamily shapeFamily;
  final int cornerRadiusDp;
  final ThemeDensity density;
  final int spacingDp;
  final ThemeDock dock;
  final ThemeHero hero;
  final ThemeFont font;
  final ThemeEmphasis emphasis;
  final ThemeMotion motion;
  final int cardOpacityPermille;
  final int backdropOpacityPermille;

  factory ThemeAppearance.fromJson(Map<String, Object?> json) {
    ThemeWire.keys(json, const {
      'shapeFamily',
      'cornerRadiusDp',
      'density',
      'spacingDp',
      'dock',
      'hero',
      'font',
      'emphasis',
      'motion',
      'cardOpacityPermille',
      'backdropOpacityPermille',
    }, field: 'appearance');
    return ThemeAppearance(
      shapeFamily: ThemeWire.enumValue(
        json['shapeFamily'],
        ThemeShapeFamily.values,
        'shapeFamily',
      ),
      cornerRadiusDp: ThemeWire.bounded(
        json['cornerRadiusDp'],
        16,
        32,
        'cornerRadiusDp',
      ),
      density: ThemeWire.enumValue(
        json['density'],
        ThemeDensity.values,
        'density',
      ),
      spacingDp: ThemeWire.bounded(json['spacingDp'], 8, 24, 'spacingDp'),
      dock: ThemeWire.enumValue(json['dock'], ThemeDock.values, 'dock'),
      hero: ThemeWire.enumValue(json['hero'], ThemeHero.values, 'hero'),
      font: ThemeWire.enumValue(json['font'], ThemeFont.values, 'font'),
      emphasis: ThemeWire.enumValue(
        json['emphasis'],
        ThemeEmphasis.values,
        'emphasis',
      ),
      motion: ThemeWire.enumValue(json['motion'], ThemeMotion.values, 'motion'),
      cardOpacityPermille: ThemeWire.bounded(
        json['cardOpacityPermille'],
        900,
        1000,
        'cardOpacityPermille',
      ),
      backdropOpacityPermille: ThemeWire.bounded(
        json['backdropOpacityPermille'],
        0,
        180,
        'backdropOpacityPermille',
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'shapeFamily': shapeFamily.name,
    'cornerRadiusDp': cornerRadiusDp,
    'density': density.name,
    'spacingDp': spacingDp,
    'dock': dock.name,
    'hero': hero.name,
    'font': font.name,
    'emphasis': emphasis.name,
    'motion': motion.name,
    'cardOpacityPermille': cardOpacityPermille,
    'backdropOpacityPermille': backdropOpacityPermille,
  };

  ThemeAppearance copyWith({
    ThemeShapeFamily? shapeFamily,
    int? cornerRadiusDp,
    ThemeDensity? density,
    int? spacingDp,
    ThemeDock? dock,
    ThemeHero? hero,
    ThemeFont? font,
    ThemeEmphasis? emphasis,
    ThemeMotion? motion,
    int? cardOpacityPermille,
    int? backdropOpacityPermille,
  }) => ThemeAppearance(
    shapeFamily: shapeFamily ?? this.shapeFamily,
    cornerRadiusDp: cornerRadiusDp ?? this.cornerRadiusDp,
    density: density ?? this.density,
    spacingDp: spacingDp ?? this.spacingDp,
    dock: dock ?? this.dock,
    hero: hero ?? this.hero,
    font: font ?? this.font,
    emphasis: emphasis ?? this.emphasis,
    motion: motion ?? this.motion,
    cardOpacityPermille: cardOpacityPermille ?? this.cardOpacityPermille,
    backdropOpacityPermille:
        backdropOpacityPermille ?? this.backdropOpacityPermille,
  );

  @override
  bool operator ==(Object other) =>
      other is ThemeAppearance &&
      shapeFamily == other.shapeFamily &&
      cornerRadiusDp == other.cornerRadiusDp &&
      density == other.density &&
      spacingDp == other.spacingDp &&
      dock == other.dock &&
      hero == other.hero &&
      font == other.font &&
      emphasis == other.emphasis &&
      motion == other.motion &&
      cardOpacityPermille == other.cardOpacityPermille &&
      backdropOpacityPermille == other.backdropOpacityPermille;

  @override
  int get hashCode => Object.hash(
    shapeFamily,
    cornerRadiusDp,
    density,
    spacingDp,
    dock,
    hero,
    font,
    emphasis,
    motion,
    cardOpacityPermille,
    backdropOpacityPermille,
  );
}

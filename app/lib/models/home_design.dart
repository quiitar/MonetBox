/// Workspace-local visual composition, independent of brightness and palette.
enum HomeDesign {
  standard,
  signal,
  editorial,
  compact,
  instrument,
  mosaic,
  prism,
  obsidian;

  static HomeDesign fromWire(String value) => HomeDesign.values.firstWhere(
    (design) => design.name == value,
    orElse: () => HomeDesign.standard,
  );

  /// Keep the storage vocabulary readable by older versions. The product
  /// projects three approved systems; retired names are accepted on read
  /// without rewriting the existing workspace preference.
  static const visibleValues = [
    standard,
    signal,
    editorial,
    instrument,
    mosaic,
  ];

  HomeDesign get canonical => switch (this) {
    compact => editorial,
    prism => instrument,
    obsidian => mosaic,
    _ => this,
  };

  bool get isLegacy => this == standard || this == signal;
}

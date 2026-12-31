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

  bool get isLegacy => this == standard || this == signal;
}

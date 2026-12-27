/// Android 12+ wallpaper palettes as returned by the existing platform
/// channel. Values are opaque unsigned ARGB after validation.
typedef AndroidTonalPalettes = Map<String, Map<String, int>>;

// Required tones match the semantic roles consumed by expressiveTheme.
// All other well-formed tones are retained unchanged. A missing required tone
// invalidates the entire palette instead of mixing unrelated color roles.
const _accentTones = {'10', '20', '30', '40', '80', '90', '100'};
const _requiredTones = <String, Set<String>>{
  'accent1': _accentTones,
  'accent2': _accentTones,
  'accent3': _accentTones,
  'neutral1': {'0', '10', '20', '30', '80', '90', '95', '99', '100'},
  'neutral2': {'30', '50', '60', '80'},
};

/// Android Color ints are signed 32-bit; test and alternate transports may
/// provide their unsigned form. Reject wider integers before masking, and
/// reject transparency rather than producing a misleading opaque swatch.
int? normalizeOpaqueArgb(Object? value) {
  if (value is! int || value < -0x80000000 || value > 0xffffffff) {
    return null;
  }
  final argb = value & 0xffffffff;
  return (argb >> 24) == 0xff ? argb : null;
}

/// Accept only a coherent palette and return a defensive copy. If the
/// platform returns a malformed or incomplete map, the caller can separately
/// use a valid single system accent or fall back to the chosen manual preset.
AndroidTonalPalettes? normalizeAndroidTonalPalettes(Object? payload) {
  if (payload is! Map<Object?, Object?>) return null;
  final normalized = <String, Map<String, int>>{};
  for (final entry in payload.entries) {
    final name = entry.key;
    final rawTones = entry.value;
    if (name is! String || rawTones is! Map<Object?, Object?>) return null;
    final tones = <String, int>{};
    for (final toneEntry in rawTones.entries) {
      final tone = toneEntry.key;
      if (tone is! String) return null;
      final number = int.tryParse(tone);
      if (number == null || number < 0 || number > 100 || tone != '$number') {
        return null;
      }
      final argb = normalizeOpaqueArgb(toneEntry.value);
      if (argb == null) return null;
      tones[tone] = argb;
    }
    normalized[name] = tones;
  }
  for (final group in _requiredTones.entries) {
    final tones = normalized[group.key];
    if (tones == null || !group.value.every(tones.containsKey)) return null;
  }
  return normalized;
}

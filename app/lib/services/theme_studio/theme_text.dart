import 'strict_theme_json.dart';

part 'theme_unicode_data.dart';

/// Matches the Unicode database used by Python 3.12's catalog validator.
/// Pinning the database avoids platform-dependent category/NFC differences.
const themeUnicodeVersion = '15.0.0';

/// The portable format accepts plain NFC text, not untrusted HTML/Markdown,
/// paths, email or URLs. Validate the original, never normalize it silently.
void validateThemeName(String name, {int maxScalars = 64}) {
  const error = ThemeFormatException(ThemeFormatCode.invalidText);
  if (maxScalars < 1 ||
      maxScalars > 80 ||
      name.isEmpty ||
      name.length > maxScalars * 2 ||
      !themeHasValidScalars(name)) {
    throw error;
  }
  final scalars = name.runes.toList(growable: false);
  if (scalars.length > maxScalars ||
      _inRanges(scalars.first, _spaceRanges) ||
      _inRanges(scalars.last, _spaceRanges)) {
    throw error;
  }
  for (final scalar in scalars) {
    if (_inRanges(scalar, _forbiddenRanges)) throw error;
  }
  // The forbidden markers are ASCII. Only W/w casefold to ASCII 'w' in
  // Unicode 15.0, so this comparison is equivalent to Python casefold for
  // this particular ASCII URL marker set.
  final lower = name.toLowerCase();
  for (final marker in const ['://', 'www.', '/', '\\', '<', '>', '@']) {
    if (lower.contains(marker)) throw error;
  }
  if (!_isNfc(scalars)) throw error;
}

/// Exact NFC comparison using the pinned canonical Unicode database. Exposed
/// independently for offline normalization conformance tests, not to mutate
/// names. Invalid UTF-16 input is never treated as normalized.
bool isThemeTextNfc(String value) {
  if (value.length > 160 || !themeHasValidScalars(value)) return false;
  final scalars = value.runes.toList(growable: false);
  return scalars.length <= 80 && _isNfc(scalars);
}

bool _inRanges(int scalar, List<int> ranges) {
  var left = 0;
  var right = ranges.length ~/ 2;
  while (left < right) {
    final midpoint = (left + right) ~/ 2;
    final start = ranges[midpoint * 2];
    final end = ranges[midpoint * 2 + 1];
    if (scalar < start) {
      right = midpoint;
    } else if (scalar > end) {
      left = midpoint + 1;
    } else {
      return true;
    }
  }
  return false;
}

const _sBase = 0xac00;
const _lBase = 0x1100;
const _vBase = 0x1161;
const _tBase = 0x11a7;
const _lCount = 19;
const _vCount = 21;
const _tCount = 28;
const _nCount = _vCount * _tCount;
const _sCount = _lCount * _nCount;

void _decompose(int scalar, List<int> output) {
  final sIndex = scalar - _sBase;
  if (sIndex >= 0 && sIndex < _sCount) {
    output.add(_lBase + sIndex ~/ _nCount);
    output.add(_vBase + (sIndex % _nCount) ~/ _tCount);
    final t = sIndex % _tCount;
    if (t != 0) output.add(_tBase + t);
    return;
  }
  final parts = _decompositions[scalar];
  if (parts == null) {
    output.add(scalar);
  } else {
    for (final part in parts) {
      _decompose(part, output);
    }
  }
}

int _classOf(int scalar) => _combiningClasses[scalar] ?? 0;

int? _compose(int first, int second) {
  // Unicode algorithmic Hangul composition (LV and LVT syllables).
  final lIndex = first - _lBase;
  final vIndex = second - _vBase;
  if (lIndex >= 0 && lIndex < _lCount && vIndex >= 0 && vIndex < _vCount) {
    return _sBase + (lIndex * _vCount + vIndex) * _tCount;
  }
  final sIndex = first - _sBase;
  final tIndex = second - _tBase;
  if (sIndex >= 0 &&
      sIndex < _sCount &&
      sIndex % _tCount == 0 &&
      tIndex > 0 &&
      tIndex < _tCount) {
    return first + tIndex;
  }
  // Non-Hangul pairs exclude all canonical composition exclusions in UCD.
  return _compositionPairs[(first << 21) | second];
}

bool _isNfc(List<int> original) {
  if (original.isEmpty) return true;
  final decomposed = <int>[];
  for (final scalar in original) {
    _decompose(scalar, decomposed);
  }
  // Canonical ordering: stable insertion by combining class within each
  // starter segment. Portable names are bounded, so this stays small.
  for (var i = 1; i < decomposed.length; i++) {
    final current = decomposed[i];
    final currentClass = _classOf(current);
    if (currentClass == 0) continue;
    var j = i;
    while (j > 0) {
      final previousClass = _classOf(decomposed[j - 1]);
      if (previousClass == 0 || previousClass <= currentClass) break;
      decomposed[j] = decomposed[j - 1];
      j--;
    }
    decomposed[j] = current;
  }
  final normalized = <int>[decomposed.first];
  var lastClass = _classOf(decomposed.first);
  var starter = lastClass == 0 ? 0 : -1;
  for (var i = 1; i < decomposed.length; i++) {
    final scalar = decomposed[i];
    final currentClass = _classOf(scalar);
    final pair = starter >= 0 && (lastClass < currentClass || lastClass == 0)
        ? _compose(normalized[starter], scalar)
        : null;
    if (pair != null) {
      normalized[starter] = pair;
    } else {
      if (currentClass == 0) starter = normalized.length;
      normalized.add(scalar);
      lastClass = currentClass;
    }
  }
  if (normalized.length != original.length) return false;
  for (var i = 0; i < original.length; i++) {
    if (normalized[i] != original[i]) return false;
  }
  return true;
}

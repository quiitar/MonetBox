import 'dart:convert';
import 'dart:typed_data';

/// Stable error codes for UI translation. Never include raw theme data, file
/// names, parser excerpts, URLs, or arbitrary exception messages in an error.
enum ThemeFormatCode {
  tooLarge,
  invalidJson,
  duplicateKey,
  invalidText,
  invalidPng,
  invalidDeflate,
  integrityMismatch,
  invalidProfile,
  unsupportedVersion,
  processingFailed,
}

final class ThemeFormatException implements Exception {
  const ThemeFormatException(this.code);

  final ThemeFormatCode code;

  @override
  String toString() => 'ThemeFormatException(${code.name})';
}

/// A narrow JSON reader for the portable theme v1 envelope. In contrast to
/// `jsonDecode`, it detects duplicate *decoded* keys at every depth and rejects
/// integer coercion/non-finite/decimal/exponent tokens before interpretation.
/// Arrays are not part of any v1 theme property. Size, depth, object width and
/// total value count are deliberately bounded before allocating collections.
Map<String, Object?> parseStrictThemeJson(Uint8List input) {
  if (input.isEmpty || input.length > _legacyBytes) _tooLarge();
  return _StrictThemeReader(_themeJsonText(input)).read();
}

const _legacyBytes = 1600000;
const _feedbackBytes = 4 * 1024 * 1024;
Never _tooLarge() => throw const ThemeFormatException(ThemeFormatCode.tooLarge);

/// The local portable reader can admit all v3 feedback controls and clips.
/// The exact old reader above stays available, including for public v1
/// documents. No version is guessed from substring scans or key ordering.
/// Only a fully parsed strict integer schemaVersion=3 can use new budgets.
Map<String, Object?> parseStrictLocalThemeJson(Uint8List input) {
  if (input.isEmpty || input.length > _feedbackBytes) _tooLarge();
  final _StrictThemeReader reader;
  final Map<String, Object?> document;
  try {
    reader = _StrictThemeReader(
      _themeJsonText(input),
      maxKeys: 128,
      maxValues: 4096,
    );
    document = reader.read();
  } on ThemeFormatException {
    // An oversized malformed envelope has not proven it is v3. Preserve the
    // original transport failure rather than granting legacy extra capacity.
    if (input.length > _legacyBytes) _tooLarge();
    rethrow;
  }
  if (document['schemaVersion'] != 3) {
    if (input.length > _legacyBytes) _tooLarge();
    if (reader.usedExpandedBudget) {
      throw const ThemeFormatException(ThemeFormatCode.invalidJson);
    }
  }
  return document;
}

String _themeJsonText(Uint8List input) {
  // Dart's UTF-8 decoder can discard a leading BOM; the portable format
  // explicitly forbids it, so check the bytes before decoding.
  if (input.length >= 3 &&
      input[0] == 0xef &&
      input[1] == 0xbb &&
      input[2] == 0xbf) {
    throw const ThemeFormatException(ThemeFormatCode.invalidJson);
  }
  final String text;
  try {
    text = utf8.decode(input, allowMalformed: false);
  } on FormatException {
    throw const ThemeFormatException(ThemeFormatCode.invalidJson);
  }
  return text;
}

/// UTF-16 strings can contain unpaired surrogates even after valid UTF-8
/// decoding, because JSON escape sequences create code units independently.
bool themeHasValidScalars(String text) {
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    if (code >= 0xd800 && code <= 0xdbff) {
      if (++i >= text.length) return false;
      final low = text.codeUnitAt(i);
      if (low < 0xdc00 || low > 0xdfff) return false;
    } else if (code >= 0xdc00 && code <= 0xdfff) {
      return false;
    }
  }
  return true;
}

final class _StrictThemeReader {
  _StrictThemeReader(
    this.text, {
    this.maxKeys = _legacyKeys,
    this.maxValues = _legacyValues,
  });

  static const _maxDepth = 8;
  static const _legacyKeys = 64;
  static const _legacyValues = 512;
  final int maxKeys;
  final int maxValues;
  bool usedExpandedBudget = false;
  final String text;
  var _offset = 0;
  var _values = 0;

  int get _peek => _offset < text.length ? text.codeUnitAt(_offset) : -1;

  Never _fail() =>
      throw const ThemeFormatException(ThemeFormatCode.invalidJson);

  bool _eat(int scalar) {
    if (_peek != scalar) return false;
    _offset++;
    return true;
  }

  void _expect(int scalar) {
    if (!_eat(scalar)) _fail();
  }

  void _skipWhite() {
    while (_peek == 0x20 || _peek == 9 || _peek == 10 || _peek == 13) {
      _offset++;
    }
  }

  Map<String, Object?> read() {
    _skipWhite();
    final value = _object(1);
    _skipWhite();
    if (_offset != text.length) _fail();
    return value;
  }

  Map<String, Object?> _object(int depth) {
    if (depth > _maxDepth) _fail();
    _expect(0x7b); // {
    final result = <String, Object?>{};
    _skipWhite();
    if (_eat(0x7d)) return result;
    while (true) {
      if (result.length >= maxKeys) _fail();
      if (result.length >= _legacyKeys) usedExpandedBudget = true;
      _skipWhite();
      final key = _string();
      if (result.containsKey(key)) {
        throw const ThemeFormatException(ThemeFormatCode.duplicateKey);
      }
      _skipWhite();
      _expect(0x3a); // :
      _skipWhite();
      result[key] = _value(depth);
      _skipWhite();
      if (_eat(0x7d)) return result;
      _expect(0x2c); // ,
    }
  }

  Object? _value(int depth) {
    if (++_values > maxValues) _fail();
    if (_values > _legacyValues) usedExpandedBudget = true;
    switch (_peek) {
      case 0x7b:
        return _object(depth + 1);
      case 0x22:
        return _string();
      case 0x74:
        _literal('true');
        return true;
      case 0x66:
        _literal('false');
        return false;
      case 0x6e:
        _literal('null');
        return null;
      default:
        if (_peek == 0x2d || _isDigit(_peek)) return _integer();
        _fail();
    }
  }

  void _literal(String value) {
    if (!text.startsWith(value, _offset)) _fail();
    _offset += value.length;
  }

  static bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

  int _integer() {
    final start = _offset;
    _eat(0x2d); // optional minus
    if (_eat(0x30)) {
      if (_isDigit(_peek)) _fail(); // leading zero
    } else {
      if (!_isDigit(_peek)) _fail();
      do {
        _offset++;
        if (_offset - start > 12) _fail();
      } while (_isDigit(_peek));
    }
    if (_peek == 0x2e || _peek == 0x65 || _peek == 0x45) _fail();
    return int.parse(text.substring(start, _offset));
  }

  static bool _isHex(int code) =>
      _isDigit(code) ||
      (code >= 0x41 && code <= 0x46) ||
      (code >= 0x61 && code <= 0x66);

  String _string() {
    final start = _offset;
    _expect(0x22);
    // Scan the token independently from its interpretation. jsonDecode is
    // used only on one already-bounded string scalar, never on an object.
    while (_offset < text.length) {
      final code = text.codeUnitAt(_offset++);
      if (code == 0x22) {
        final String value;
        try {
          value = jsonDecode(text.substring(start, _offset)) as String;
        } on FormatException {
          _fail();
        }
        if (!themeHasValidScalars(value)) _fail();
        return value;
      }
      if (code < 0x20) _fail();
      if (code == 0x5c) {
        final escaped = _peek;
        if (escaped < 0) _fail();
        _offset++;
        if (escaped == 0x75) {
          for (var i = 0; i < 4; i++) {
            if (!_isHex(_peek)) _fail();
            _offset++;
          }
        } else if (escaped != 0x22 &&
            escaped != 0x5c &&
            escaped != 0x2f &&
            escaped != 0x62 &&
            escaped != 0x66 &&
            escaped != 0x6e &&
            escaped != 0x72 &&
            escaped != 0x74) {
          _fail();
        }
      }
    }
    _fail();
  }
}

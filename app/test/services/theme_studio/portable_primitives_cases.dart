// Pure Dart cases, also registered by the Flutter test wrapper.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:lxbox/services/theme_studio/canonical_png.dart';
import 'package:lxbox/services/theme_studio/strict_deflate_frame.dart';
import 'package:lxbox/services/theme_studio/strict_theme_json.dart';
import 'package:lxbox/services/theme_studio/theme_text.dart';

typedef PortableCase = (String, void Function());

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

void rejects(void Function() action, {ThemeFormatCode? code}) {
  try {
    action();
  } on ThemeFormatException catch (error) {
    check(
      code == null || error.code == code,
      'unexpected error code ${error.code}; wanted $code',
    );
    check(
      !error.toString().contains('private-secret'),
      'exception exposed input',
    );
    return;
  }
  throw StateError('Expected a typed rejection');
}

Uint8List _u32(int value) =>
    (ByteData(4)..setUint32(0, value)).buffer.asUint8List();

// Independent simple CRC implementation for fixture construction.
int _crc(List<int> value) {
  var crc = 0xffffffff;
  for (final b in value) {
    crc ^= b;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

List<int> pngChunk(String type, List<int> data) {
  final body = [...ascii.encode(type), ...data];
  return [..._u32(data.length), ...body, ..._u32(_crc(body))];
}

Uint8List png({
  int width = 2,
  int height = 2,
  int color = 2,
  int depth = 8,
  int interlace = 0,
  List<int>? raw,
  List<int>? compressed,
  List<int> beforeIdat = const [],
  List<int> afterIdat = const [],
  bool splitIdat = false,
}) {
  final header = [
    ..._u32(width),
    ..._u32(height),
    depth,
    color,
    0,
    0,
    interlace,
  ];
  final normal =
      raw ??
      [
        for (var y = 0; y < height; y++) ...[
          0,
          ...List<int>.filled(width * (color == 6 ? 4 : 3), 0x33),
        ],
      ];
  final payload = compressed ?? ZLibEncoder().convert(normal);
  return Uint8List.fromList([
    137,
    80,
    78,
    71,
    13,
    10,
    26,
    10,
    ...pngChunk('IHDR', header),
    ...beforeIdat,
    if (splitIdat) ...[
      ...pngChunk('IDAT', payload.sublist(0, payload.length ~/ 2)),
      ...pngChunk('IDAT', []),
      ...pngChunk('IDAT', payload.sublist(payload.length ~/ 2)),
    ] else
      ...pngChunk('IDAT', payload),
    ...afterIdat,
    ...pngChunk('IEND', []),
  ]);
}

final List<PortableCase> portablePrimitivesCases = [
  (
    'strict JSON decodes valid objects, scalars and escapes without coercion',
    () {
      final input = parseStrictThemeJson(
        bytes(
          r'{"name":"\u0422ема 😀","nested":{"n":-7,"flag":true,"none":null}}',
        ),
      );
      check(input['name'] == 'Тема 😀', 'escaped scalar mismatch');
      final nested = input['nested']! as Map<String, Object?>;
      check(
        nested['n'] == -7 &&
            nested['flag'] == true &&
            nested.containsKey('none'),
        'scalar mismatch',
      );
    },
  ),
  (
    'JSON rejects duplicate literal and escaped-equivalent keys at every depth',
    () {
      for (final text in [
        r'{"format":"a","format":"b"}',
        r'{"nested":{"seed":"a","se\u0065d":"b"}}',
        r'{"\uD83D\uDE00":1,"😀":2}',
      ]) {
        rejects(
          () => parseStrictThemeJson(bytes(text)),
          code: ThemeFormatCode.duplicateKey,
        );
      }
    },
  ),
  (
    'JSON rejects BOM, malformed UTF8, invalid scalar or mismatched escape',
    () {
      rejects(
        () => parseStrictThemeJson(
          Uint8List.fromList([0xef, 0xbb, 0xbf, 123, 125]),
        ),
      );
      rejects(
        () => parseStrictThemeJson(
          Uint8List.fromList([123, 34, 0xff, 34, 58, 49, 125]),
        ),
      );
      for (final text in [
        r'{"name":"\uD800"}',
        r'{"name":"\uDC00"}',
        r'{"name":"\uD800\u0041"}',
        r'{"name":"\q"}',
        r'{"name":"\uZZZZ"}',
        '{"name":"\n"}',
      ]) {
        rejects(() => parseStrictThemeJson(bytes(text)));
      }
    },
  ),
  (
    'JSON rejects non-integer tokens, bad syntax and trailing data',
    () {
      for (final text in [
        '[]',
        '{}{}',
        '{"n":1.0}',
        '{"n":1e0}',
        '{"n":01}',
        '{"n":NaN}',
        '{"n":Infinity}',
        '{"n":+1}',
        '{"n":1234567890123}',
        '{"n":1,}',
        '{"n":1 "m":2}',
        '{"n":[1]}',
        '{"private-secret":}',
      ]) {
        rejects(() => parseStrictThemeJson(bytes(text)));
      }
    },
  ),
  (
    'JSON limits input before decode, nesting, key count and value budget',
    () {
      final exact = Uint8List(1600000)..fillRange(0, 1600000, 0x20);
      exact[0] = 123;
      exact[1] = 125;
      check(parseStrictThemeJson(exact).isEmpty, 'byte limit boundary');
      rejects(
        () => parseStrictThemeJson(Uint8List(1600001)),
        code: ThemeFormatCode.tooLarge,
      );
      rejects(
        () => parseStrictThemeJson(
          bytes(
            '${List.filled(12, '{"x":').join()}0${List.filled(12, '}').join()}',
          ),
        ),
      );
      rejects(
        () => parseStrictThemeJson(
          bytes('{${List.generate(65, (i) => '"k$i":0').join(',')}}'),
        ),
      );
      rejects(
        () => parseStrictThemeJson(
          bytes(
            '{${List.generate(60, (i) => '"k$i":{${List.generate(12, (j) => '"s$j":0').join(',')}}').join(',')}}',
          ),
        ),
      );
    },
  ),
  (
    'text accepts NFC Unicode scalar names and exact length boundary',
    () {
      for (final name in [
        'MonetBox',
        'Тема Ёж',
        '主题·港湾',
        'Café',
        '한글',
        '𐐷',
        '😀' * 64,
        'العربية',
      ]) {
        validateThemeName(name);
      }
      rejects(() => validateThemeName('😀' * 65));
      rejects(() => validateThemeName(''));
    },
  ),
  (
    'text rejects decomposed/composably noncanonical Unicode, including Hangul',
    () {
      for (final name in [
        'Cafe\u0301',
        '\u1100\u1161',
        '\u212B',
        'a\u0315\u0300',
        '\u00C9\u0327',
        '\u0340',
        '\u0F73',
      ]) {
        rejects(
          () => validateThemeName(name),
          code: ThemeFormatCode.invalidText,
        );
      }
      // A canonical combining mark may be valid when no composition exists.
      validateThemeName('q\u0327\u0301');
    },
  ),
  (
    'text rejects C categories, separators, edge spaces and address markers',
    () {
      for (final name in [
        ' x',
        'x\u00a0',
        'a\u202eb',
        'a\u200db',
        'a\ue000b',
        'a\u0378b',
        'a\u2028b',
        'a\u2029b',
        'a\n',
        'a\u0000b',
        'https://x',
        'WWW.example',
        'a/b',
        'a\\b',
        '<x>',
        'x@y',
        'a\uD800b',
      ]) {
        rejects(
          () => validateThemeName(name),
          code: ThemeFormatCode.invalidText,
        );
      }
    },
  ),
  (
    'strict deflate verifies stored/fixed/dynamic streams and expected count',
    () {
      final data = List<int>.generate(
        25000,
        (i) => (i % 23 == 0 ? i % 255 : i % 7),
      );
      final blockTypes = <int>{};
      for (final encoder in [
        ZLibEncoder(level: 0),
        ZLibEncoder(strategy: ZLibOption.strategyFixed),
        ZLibEncoder(level: 9),
      ]) {
        final compressed = Uint8List.fromList(encoder.convert(data));
        blockTypes.add((compressed[2] >> 1) & 3);
        StrictDeflateFrame.verify(compressed, expectedBytes: data.length);
        rejects(
          () => StrictDeflateFrame.verify(
            compressed,
            expectedBytes: data.length - 1,
          ),
        );
        rejects(
          () => StrictDeflateFrame.verify(
            compressed,
            expectedBytes: data.length + 1,
          ),
        );
      }
      check(
        blockTypes.containsAll([0, 1, 2]),
        'fixtures did not exercise all DEFLATE block types',
      );
    },
  ),
  (
    'strict deflate rejects truncation, appended bytes, concatenation and checksum mismatch',
    () {
      final data = [0, 1, 2, 3];
      final z = ZLibEncoder().convert(data);
      for (final bad in [
        [...z, 9],
        z.sublist(0, z.length - 1),
        z.sublist(0, z.length - 4),
        [...z, ...z],
        [...z.sublist(0, z.length - 1), z.last ^ 1],
        z.sublist(0, 3),
      ]) {
        rejects(
          () => StrictDeflateFrame.verify(
            Uint8List.fromList(bad),
            expectedBytes: data.length,
          ),
        );
      }
    },
  ),
  (
    'strict deflate rejects malformed header, reserved block and stored LEN/NLEN',
    () {
      final stored = ZLibEncoder(level: 0).convert([0, 1, 2, 3]);
      for (final pair in [
        (0, 0),
        (1, stored[1] ^ 1),
        (2, stored[2] | 6),
        (5, stored[5] ^ 1),
      ]) {
        final bad = [...stored];
        bad[pair.$1] = pair.$2;
        rejects(
          () => StrictDeflateFrame.verify(
            Uint8List.fromList(bad),
            expectedBytes: 4,
          ),
        );
      }
      rejects(
        () => StrictDeflateFrame.verify(
          Uint8List.fromList(stored),
          expectedBytes: 6001601,
        ),
      );
    },
  ),

  (
    'strict DEFLATE rejects invalid dynamic trees and reserved or impossible backreferences',
    () {
      // RFC 1951 fields are packed LSB-first, whereas the few canonical fixed
      // Huffman codes below are emitted MSB-first via chronological bits.
      List<int> packed(List<int> bits) {
        final output = List<int>.filled((bits.length + 7) ~/ 8, 0);
        for (var i = 0; i < bits.length; i++) {
          output[i ~/ 8] |= bits[i] << (i % 8);
        }
        return output;
      }

      List<int> field(int value, int count) => [
        for (var i = 0; i < count; i++) (value >> i) & 1,
      ];
      List<int> canonical(int value, int count) => [
        for (var i = count - 1; i >= 0; i--) (value >> i) & 1,
      ];
      final cases = [
        // Fixed literal/length code 257 (length 3), distance 0 before any output.
        [
          ...field(1, 1),
          ...field(1, 2),
          ...canonical(1, 7),
          ...canonical(0, 5),
        ],
        // Fixed code 286 is reserved.
        [...field(1, 1), ...field(1, 2), ...canonical(0xc6, 8)],
        // Dynamic header HLIT=288 is out of range.
        [
          ...field(1, 1),
          ...field(2, 2),
          ...field(31, 5),
          ...field(0, 5),
          ...field(0, 4),
        ],
        // Oversubscribed code-length tree: four one-bit symbols.
        [
          ...field(1, 1),
          ...field(2, 2),
          ...field(0, 5),
          ...field(0, 5),
          ...field(0, 4),
          for (var i = 0; i < 4; i++) ...field(1, 3),
        ],
        // Code-length repeat 16 appears before any previous length (complete
        // tree containing 0 and 16, whose canonical codes are 0 and 1).
        [
          ...field(1, 1),
          ...field(2, 2),
          ...field(0, 5),
          ...field(0, 5),
          ...field(0, 4),
          ...field(1, 3),
          ...field(0, 3),
          ...field(0, 3),
          ...field(1, 3),
          1,
        ],
      ];
      for (final bits in cases) {
        final raw = Uint8List.fromList([
          0x78,
          0x01,
          ...packed(bits),
          0,
          0,
          0,
          1,
        ]);
        rejects(
          () => StrictDeflateFrame.verify(raw, expectedBytes: 3),
          code: ThemeFormatCode.invalidDeflate,
        );
      }
      final flg = List.generate(
        256,
        (i) => i,
      ).firstWhere((x) => (x & 0x20) != 0 && ((0x78 << 8) | x) % 31 == 0);
      rejects(
        () => StrictDeflateFrame.verify(
          Uint8List.fromList([0x78, flg, 0, 0, 0, 0, 0, 1]),
          expectedBytes: 1,
        ),
        code: ThemeFormatCode.invalidDeflate,
      );
    },
  ),
  (
    'canonical PNG supports RGB, RGBA and split/empty IDAT',
    () {
      for (final fixture in [png(), png(color: 6), png(splitIdat: true)]) {
        final info = CanonicalPng.validate(fixture);
        check(info.width == 2 && info.height == 2, 'wrong dimensions');
      }
    },
  ),
  (
    'PNG rejects ancillary/animation/other chunks, wrong order and trailing data',
    () {
      for (final fixture in [
        png(beforeIdat: pngChunk('acTL', List.filled(8, 0))),
        png(beforeIdat: pngChunk('eXIf', [0])),
        png(beforeIdat: pngChunk('tEXt', [0])),
        png(beforeIdat: pngChunk('PLTE', [0, 0, 0])),
        png(beforeIdat: pngChunk('IHDR', List.filled(13, 0))),
        png(afterIdat: pngChunk('IEND', [])),
        Uint8List.fromList([...png(), 0]),
        Uint8List.fromList([
          ...png().sublist(0, png().length - 1),
          png().last ^ 1,
        ]),
        Uint8List.fromList([71, 73, 70, 56, 57, 97]),
      ]) {
        rejects(() => CanonicalPng.validate(fixture));
      }
    },
  ),
  (
    'PNG enforces declared image/pixel/byte/chunk bounds and canonical properties',
    () {
      for (final fixture in [
        png(width: 1601, height: 1, raw: [0]),
        png(width: 1600, height: 1600, raw: [0]),
        png(width: 0, raw: [0]),
        png(depth: 16, raw: [0]),
        png(color: 3, raw: [0]),
        png(interlace: 1),
        png(
          beforeIdat: [for (var i = 0; i < 256; i++) ...pngChunk('IDAT', [])],
        ),
      ]) {
        rejects(() => CanonicalPng.validate(fixture));
      }
      rejects(() => CanonicalPng.validate(Uint8List(524289)));
      rejects(() => CanonicalPng.validate(png(), pixelLimit: 3));
      rejects(() => CanonicalPng.validate(png(), sideLimit: 1));
    },
  ),
  (
    'PNG verifies exact row filters and inflated size before render',
    () {
      final valid = [0, ...List.filled(6, 0), 4, ...List.filled(6, 1)];
      CanonicalPng.validate(png(raw: valid));
      for (final raw in [
        [5, ...valid.skip(1)],
        [...valid, 0],
        valid.sublist(0, 13),
        List.filled(100000, 0),
      ]) {
        rejects(() => CanonicalPng.validate(png(raw: raw)));
      }
      final z = ZLibEncoder().convert(valid);
      for (final bad in [
        [...z, 5],
        z.sublist(0, z.length - 1),
        [...z, ...z],
      ]) {
        rejects(() => CanonicalPng.validate(png(compressed: bad)));
      }
    },
  ),
];

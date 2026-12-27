import 'dart:io';
import 'dart:typed_data';

import 'strict_theme_json.dart';

/// PNG's one RFC 1950 zlib stream containing RFC 1951 DEFLATE blocks.
///
/// Dart's ZLibDecoder does not expose its consumed-input/finished flags; it
/// accepts some truncated trailers, trailing junk and concatenated streams.
/// A bounded structural walk establishes the exact final block and decoded
/// byte count first, without inflating data or allocating a sliding window.
/// Then an independent streaming system decoder validates the actual bytes,
/// optional PNG row filters and Adler-32. Both passes must succeed.
abstract final class StrictDeflateFrame {
  static const maxInflatedBytes = 6001600; // 1.5M RGBA pixels + 1600 row bytes
  static const _maxCompressedBytes = 524288;

  static void verify(
    Uint8List data, {
    required int expectedBytes,
    int? rowStride,
  }) => _verify(
    data,
    expectedBytes: expectedBytes,
    rowStride: rowStride,
    compressedLimit: _maxCompressedBytes,
    inflatedLimit: maxInflatedBytes,
  );

  /// Local gallery transport has larger, independent limits. It still proves
  /// exactly one zlib frame before the platform decoder sees the source PNG.
  /// The portable entry point above never accepts these larger budgets.
  static void verifyLocalPng(
    Uint8List data, {
    required int expectedBytes,
    int? rowStride,
  }) => _verify(
    data,
    expectedBytes: expectedBytes,
    rowStride: rowStride,
    compressedLimit: 8 * 1024 * 1024,
    inflatedLimit: 128040000, // 16M RGBA16 pixels plus Adam7 filter bytes.
  );

  static void _verify(
    Uint8List data, {
    required int expectedBytes,
    required int? rowStride,
    required int compressedLimit,
    required int inflatedLimit,
  }) {
    if (data.length < 6 ||
        data.length > compressedLimit ||
        expectedBytes < 1 ||
        expectedBytes > inflatedLimit ||
        (rowStride != null &&
            (rowStride < 1 || expectedBytes % rowStride != 0))) {
      _invalid();
    }
    final cmf = data[0];
    final flg = data[1];
    final cinfo = cmf >> 4;
    // Compression method 8; a legal window; valid FCHECK; no preset dictionary.
    if ((cmf & 15) != 8 ||
        cinfo > 7 ||
        ((cmf << 8) | flg) % 31 != 0 ||
        (flg & 0x20) != 0) {
      _invalid();
    }
    final trailerOffset = data.length - 4;
    final scanner = _FrameScanner(
      _Bits(data, 2, trailerOffset),
      expectedBytes,
      1 << (cinfo + 8),
    );
    scanner.scan();
    final declaredAdler = ByteData.sublistView(data).getUint32(trailerOffset);
    final sink = _BoundedInflateSink(expectedBytes, rowStride);
    try {
      final decoder = ZLibDecoder().startChunkedConversion(sink);
      // The stream was structurally bounded already. Feed small chunks and
      // never retain the decompressed image in this validation pass.
      for (var i = 0; i < data.length; i += 4096) {
        final end = i + 4096 < data.length ? i + 4096 : data.length;
        decoder.add(Uint8List.sublistView(data, i, end));
      }
      decoder.close();
    } on ThemeFormatException {
      rethrow;
    } catch (_) {
      _invalid();
    }
    if (!sink.closed ||
        sink.count != expectedBytes ||
        sink.adler != declaredAdler) {
      _invalid();
    }
  }
}

Never _invalid() =>
    throw const ThemeFormatException(ThemeFormatCode.invalidDeflate);

/// A monotonically increasing bit cursor limited to the proposed DEFLATE
/// payload, excluding the four required zlib trailer bytes. Fields are read
/// least-significant-bit first; Huffman code bits are assembled separately in
/// canonical (most-significant-first) order.
final class _Bits {
  _Bits(this.data, int start, int end) : _bit = start * 8, _limit = end * 8;

  final Uint8List data;
  int _bit;
  final int _limit;

  int read(int count) {
    if (count < 0 || count > 16 || count > _limit - _bit) _invalid();
    var result = 0;
    for (var i = 0; i < count; i++) {
      result |= ((data[_bit >> 3] >> (_bit & 7)) & 1) << i;
      _bit++;
    }
    return result;
  }

  void align() {
    _bit = (_bit + 7) & ~7;
    if (_bit > _limit) _invalid();
  }

  void skipBytes(int count) {
    if ((_bit & 7) != 0 || count < 0 || count > (_limit - _bit) ~/ 8) {
      _invalid();
    }
    _bit += count * 8;
  }

  bool get finished => _bit == _limit;
}

enum _TreeKind { codeLengths, literals, distances }

/// A small canonical Huffman tree represented by lengths, starting code and
/// symbols in canonical order. No lookup larger than the 288-symbol alphabet.
final class _Huffman {
  _Huffman(List<int> lengths, _TreeKind kind)
    : _counts = List<int>.filled(16, 0),
      _firstCodes = List<int>.filled(16, 0),
      _firstSymbols = List<int>.filled(16, 0) {
    for (final length in lengths) {
      if (length < 0 || length > 15) _invalid();
      if (length != 0) {
        _counts[length]++;
        if (length > _maxBits) _maxBits = length;
      }
    }
    if (_maxBits == 0) {
      // RFC 1951 permits an unused empty dynamic distance alphabet for
      // literal-only blocks. Attempting to decode a distance will still fail.
      if (kind != _TreeKind.distances) _invalid();
      return;
    }
    var left = 1;
    for (var length = 1; length <= 15; length++) {
      left = (left << 1) - _counts[length];
      if (left < 0) _invalid(); // oversubscribed tree
    }
    // Same completeness rule as zlib: a code-length tree must be complete;
    // literal/distance trees may use the RFC's one-code (one-bit) case.
    if (left != 0 && (kind == _TreeKind.codeLengths || _maxBits != 1)) {
      _invalid();
    }
    var code = 0;
    var symbolOffset = 0;
    for (var length = 1; length <= 15; length++) {
      code = (code + _counts[length - 1]) << 1;
      _firstCodes[length] = code;
      _firstSymbols[length] = symbolOffset;
      symbolOffset += _counts[length];
    }
    _symbols.addAll(List<int>.filled(symbolOffset, 0));
    final positions = [..._firstSymbols];
    for (var symbol = 0; symbol < lengths.length; symbol++) {
      final length = lengths[symbol];
      if (length != 0) _symbols[positions[length]++] = symbol;
    }
  }

  final List<int> _counts, _firstCodes, _firstSymbols;
  final List<int> _symbols = [];
  var _maxBits = 0;

  int symbol(_Bits bits) {
    var code = 0;
    for (var length = 1; length <= _maxBits; length++) {
      code = (code << 1) | bits.read(1);
      final offset = code - _firstCodes[length];
      if (offset >= 0 && offset < _counts[length]) {
        return _symbols[_firstSymbols[length] + offset];
      }
    }
    _invalid();
  }
}

final class _FrameScanner {
  _FrameScanner(this.bits, this.expected, this.windowSize);

  final _Bits bits;
  final int expected, windowSize;
  var _produced = 0;

  static final _fixedLiterals = _Huffman([
    ...List<int>.filled(144, 8),
    ...List<int>.filled(112, 9),
    ...List<int>.filled(24, 7),
    ...List<int>.filled(8, 8),
  ], _TreeKind.literals);
  static final _fixedDistances = _Huffman(
    List<int>.filled(32, 5),
    _TreeKind.distances,
  );

  static const _lengthBase = [
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
    13,
    15,
    17,
    19,
    23,
    27,
    31,
    35,
    43,
    51,
    59,
    67,
    83,
    99,
    115,
    131,
    163,
    195,
    227,
    258,
  ];
  static const _lengthExtra = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    1,
    1,
    1,
    1,
    2,
    2,
    2,
    2,
    3,
    3,
    3,
    3,
    4,
    4,
    4,
    4,
    5,
    5,
    5,
    5,
    0,
  ];
  static const _distanceBase = [
    1,
    2,
    3,
    4,
    5,
    7,
    9,
    13,
    17,
    25,
    33,
    49,
    65,
    97,
    129,
    193,
    257,
    385,
    513,
    769,
    1025,
    1537,
    2049,
    3073,
    4097,
    6145,
    8193,
    12289,
    16385,
    24577,
  ];
  static const _distanceExtra = [
    0,
    0,
    0,
    0,
    1,
    1,
    2,
    2,
    3,
    3,
    4,
    4,
    5,
    5,
    6,
    6,
    7,
    7,
    8,
    8,
    9,
    9,
    10,
    10,
    11,
    11,
    12,
    12,
    13,
    13,
  ];
  static const _codeLengthOrder = [
    16,
    17,
    18,
    0,
    8,
    7,
    9,
    6,
    10,
    5,
    11,
    4,
    12,
    3,
    13,
    2,
    14,
    1,
    15,
  ];

  void scan() {
    bool finalBlock;
    do {
      finalBlock = bits.read(1) == 1;
      switch (bits.read(2)) {
        case 0:
          _stored();
        case 1:
          _compressed(_fixedLiterals, _fixedDistances);
        case 2:
          final (literals, distances) = _dynamicTrees();
          _compressed(literals, distances);
        default:
          _invalid();
      }
    } while (!finalBlock);
    // RFC 1951's final block may leave unused bits in its last byte. There
    // must be no other bytes before the required Adler-32 trailer.
    bits.align();
    if (!bits.finished || _produced != expected) _invalid();
  }

  void _add(int count) {
    if (count < 0 || count > expected - _produced) _invalid();
    _produced += count;
  }

  void _stored() {
    bits.align();
    final length = bits.read(16);
    final complement = bits.read(16);
    if ((length ^ complement) != 0xffff) _invalid();
    _add(length);
    bits.skipBytes(length);
  }

  (_Huffman, _Huffman) _dynamicTrees() {
    final literalCount = bits.read(5) + 257;
    final distanceCount = bits.read(5) + 1;
    final codeLengthCount = bits.read(4) + 4;
    if (literalCount > 286 || distanceCount > 32) _invalid();
    final codeLengths = List<int>.filled(19, 0);
    for (var i = 0; i < codeLengthCount; i++) {
      codeLengths[_codeLengthOrder[i]] = bits.read(3);
    }
    final tree = _Huffman(codeLengths, _TreeKind.codeLengths);
    final total = literalCount + distanceCount;
    final lengths = <int>[];
    while (lengths.length < total) {
      final symbol = tree.symbol(bits);
      if (symbol <= 15) {
        lengths.add(symbol);
      } else {
        final int count, value;
        switch (symbol) {
          case 16:
            if (lengths.isEmpty) _invalid();
            count = bits.read(2) + 3;
            value = lengths.last;
          case 17:
            count = bits.read(3) + 3;
            value = 0;
          case 18:
            count = bits.read(7) + 11;
            value = 0;
          default:
            _invalid();
        }
        if (count > total - lengths.length) _invalid();
        for (var i = 0; i < count; i++) {
          lengths.add(value);
        }
      }
    }
    if (lengths[256] == 0) _invalid(); // no end-of-block code
    return (
      _Huffman(lengths.sublist(0, literalCount), _TreeKind.literals),
      _Huffman(lengths.sublist(literalCount), _TreeKind.distances),
    );
  }

  void _compressed(_Huffman literals, _Huffman distances) {
    while (true) {
      final symbol = literals.symbol(bits);
      if (symbol < 256) {
        _add(1);
      } else if (symbol == 256) {
        return;
      } else {
        final li = symbol - 257;
        if (li >= _lengthBase.length) _invalid(); // reserved 286/287
        final length = _lengthBase[li] + bits.read(_lengthExtra[li]);
        final ds = distances.symbol(bits);
        if (ds >= _distanceBase.length) _invalid(); // reserved 30/31
        final distance = _distanceBase[ds] + bits.read(_distanceExtra[ds]);
        if (distance > _produced || distance > windowSize) _invalid();
        _add(length);
      }
    }
  }
}

final class _BoundedInflateSink implements Sink<List<int>> {
  _BoundedInflateSink(this.expected, this.stride);

  final int expected;
  final int? stride;
  var count = 0;
  var _nextFilter = 0;
  var _a = 1;
  var _b = 0;
  var closed = false;
  int get adler => (_b << 16) | _a;

  @override
  void add(List<int> data) {
    if (closed || data.length > expected - count) _invalid();
    for (final byte in data) {
      if (stride != null && count == _nextFilter) {
        if (byte > 4) _invalid();
        _nextFilter += stride!;
      }
      _a = (_a + byte) % 65521;
      _b = (_b + _a) % 65521;
      count++;
    }
  }

  @override
  void close() {
    if (count != expected) _invalid();
    closed = true;
  }
}

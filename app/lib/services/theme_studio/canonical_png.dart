import 'dart:typed_data';

import 'strict_deflate_frame.dart';
import 'strict_theme_json.dart';

final class CanonicalPngInfo {
  const CanonicalPngInfo(this.width, this.height);
  final int width, height;
}

/// The portable v1 PNG subset: RGB/RGBA8, static, no metadata or ancillary
/// chunks. Validates the entire byte stream before any platform image decoder
/// sees it. Dimensions and resource caps are checked before inflation.
abstract final class CanonicalPng {
  static const maxBytes = 524288;
  static const maxSide = 1600;
  static const maxPixels = 1500000;
  static const maxChunks = 256;
  static const previewMaxBytes = 262144;
  static const previewMaxSide = 960;
  static const previewMaxPixels = 600000;

  static const _signature = [137, 80, 78, 71, 13, 10, 26, 10];
  static const _ihdr = 0x49484452;
  static const _idat = 0x49444154;
  static const _iend = 0x49454e44;

  static CanonicalPngInfo validate(
    Uint8List raw, {
    int byteLimit = maxBytes,
    int sideLimit = maxSide,
    int pixelLimit = maxPixels,
  }) {
    if (byteLimit < 1 ||
        byteLimit > maxBytes ||
        sideLimit < 1 ||
        sideLimit > maxSide ||
        pixelLimit < 1 ||
        pixelLimit > maxPixels) {
      _invalid();
    }
    if (raw.length <= _signature.length || raw.length > byteLimit) _invalid();
    for (var i = 0; i < _signature.length; i++) {
      if (raw[i] != _signature[i]) _invalid();
    }
    final data = ByteData.sublistView(raw);
    final compressed = BytesBuilder(copy: false);
    var cursor = _signature.length;
    var chunks = 0;
    int? width, height, channels;
    var ended = false;
    while (cursor < raw.length) {
      if (++chunks > maxChunks || raw.length - cursor < 12 || ended) _invalid();
      final length = data.getUint32(cursor);
      if (length > raw.length - cursor - 12) _invalid();
      final kind = data.getUint32(cursor + 4);
      final body = cursor + 8;
      final bodyEnd = body + length;
      final declaredCrc = data.getUint32(bodyEnd);
      if (_crc32(raw, cursor + 4, bodyEnd) != declaredCrc) _invalid();
      switch (kind) {
        case _ihdr:
          if (chunks != 1 || length != 13) _invalid();
          width = data.getUint32(body);
          height = data.getUint32(body + 4);
          if (width < 1 ||
              height < 1 ||
              width > sideLimit ||
              height > sideLimit ||
              width * height > pixelLimit) {
            _invalid();
          }
          final color = raw[body + 9];
          if (raw[body + 8] != 8 ||
              (color != 2 && color != 6) ||
              raw[body + 10] != 0 ||
              raw[body + 11] != 0 ||
              raw[body + 12] != 0) {
            _invalid();
          }
          channels = color == 2 ? 3 : 4;
        case _idat:
          if (width == null) _invalid();
          compressed.add(Uint8List.sublistView(raw, body, bodyEnd));
        case _iend:
          if (width == null || compressed.isEmpty || length != 0) _invalid();
          ended = true;
        default:
          // Includes APNG, ICC/EXIF, text, arbitrary ancillary and unknown
          // critical chunks. Consecutive IDAT is automatic with this whitelist.
          _invalid();
      }
      cursor = bodyEnd + 4;
    }
    if (!ended || width == null || height == null || channels == null) {
      _invalid();
    }
    final stride = 1 + width * channels;
    StrictDeflateFrame.verify(
      compressed.takeBytes(),
      expectedBytes: stride * height,
      rowStride: stride,
    );
    return CanonicalPngInfo(width, height);
  }

  static final _crcTable = List<int>.generate(256, (index) {
    var value = index;
    for (var i = 0; i < 8; i++) {
      value = (value & 1) != 0 ? (value >> 1) ^ 0xedb88320 : value >> 1;
    }
    return value;
  }, growable: false);

  static int _crc32(Uint8List bytes, int start, int end) {
    var crc = 0xffffffff;
    for (var i = start; i < end; i++) {
      crc = _crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >> 8);
    }
    return crc ^ 0xffffffff;
  }

  static Never _invalid() =>
      throw const ThemeFormatException(ThemeFormatCode.invalidPng);
}

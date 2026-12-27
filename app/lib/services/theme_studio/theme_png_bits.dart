import 'dart:typed_data';

/// Local gallery wire helpers. The strict portable validator is independent.
abstract final class ThemePngBits {
  static const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

  static final _crcTable = List<int>.generate(256, (index) {
    var value = index;
    for (var i = 0; i < 8; i++) {
      value = (value & 1) != 0 ? (value >> 1) ^ 0xedb88320 : value >> 1;
    }
    return value;
  }, growable: false);

  static int crc32(List<int> bytes, int start, int end) {
    var crc = 0xffffffff;
    for (var i = start; i < end; i++) {
      crc = _crcTable[(crc ^ bytes[i]) & 0xff] ^ (crc >> 8);
    }
    return crc ^ 0xffffffff;
  }

  /// A length, four-byte ASCII type, payload and industry-standard CRC.
  static void addChunk(BytesBuilder out, String kind, List<int> data) {
    assert(kind.length == 4);
    final sector = Uint8List(12 + data.length);
    final fields = ByteData.sublistView(sector)..setUint32(0, data.length);
    sector.setRange(4, 8, kind.codeUnits);
    sector.setRange(8, 8 + data.length, data);
    fields.setUint32(8 + data.length, crc32(sector, 4, 8 + data.length));
    out.add(sector);
  }
}

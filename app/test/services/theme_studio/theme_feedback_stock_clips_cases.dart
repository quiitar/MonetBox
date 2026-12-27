import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lxbox/models/theme_feedback.dart';
import 'package:lxbox/services/theme_studio/canonical_wav.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_stock_clips.dart';

void check(bool valid, String reason) {
  if (!valid) throw StateError(reason);
}

void main() {
  final seen = <String>{};
  for (final earcon in ThemeFeedbackEarcon.values) {
    final bytes = ThemeFeedbackStockClips.bytes(earcon);
    final samples = CanonicalWav.validate(bytes);
    check(samples >= 480 && samples <= 4800, 'not a short UI sound');
    final pcm = Int16List(samples);
    final content = ByteData.sublistView(bytes, 44);
    for (var i = 0; i < samples; i++) {
      pcm[i] = content.getInt16(i * 2, Endian.little);
    }
    check(pcm.first == 0 && pcm.last == 0, 'abrupt endpoints');
    check(pcm.any((value) => value.abs() > 100), 'inaudible cue');
    check(pcm.every((value) => value.abs() < 16384), 'excessive peak');
    final hash = sha256.convert(bytes).toString();
    check(seen.add(hash), 'distinct cue reused');
    check(
      hash == sha256.convert(ThemeFeedbackStockClips.bytes(earcon)).toString(),
      'non deterministic',
    );
    try {
      bytes[0] = 0;
      throw StateError('mutable stock sound');
    } on UnsupportedError {
      // Expected.
    }
  }
  check(seen.length == 4, 'stock cue coverage');
}

import 'dart:convert';
import 'dart:math';

import '../../models/server_list.dart';
import 'catalog.dart';

String generateDeviceHwid() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String exportDeviceProfile(SubscriptionIdentityOverride profile) => jsonEncode({
  'x-hwid': profile.hwid,
  'x-device-model': profile.deviceModel,
  'x-device-os': profile.deviceOs,
  'x-ver-os': profile.verOs,
  'User-Agent': profile.userAgent,
});

SubscriptionIdentityOverride importDeviceProfile(String text) {
  if (text.length > 8192) {
    throw const FormatException('Device profile is too large');
  }
  final value = jsonDecode(text);
  if (value is! Map<String, dynamic> ||
      value.length != identityHeaderNames.length ||
      !value.entries.every(
        (e) =>
            identityHeaderNames.contains(e.key) &&
            e.value is String &&
            isIdentityHeaderValue(e.value as String),
      ) ||
      (value['x-hwid'] as String).trim().isEmpty) {
    throw const FormatException('Invalid device profile');
  }
  return SubscriptionIdentityOverride(
    hwid: value['x-hwid'] as String,
    deviceModel: value['x-device-model'] as String,
    deviceOs: value['x-device-os'] as String,
    verOs: value['x-ver-os'] as String,
    userAgent: value['User-Agent'] as String,
    sendHwid: true,
  );
}

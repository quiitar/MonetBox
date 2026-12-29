import 'dart:io';

import '../../models/server_list.dart';
import '../subscription/subscription_identity.dart';
import '../subscription/user_agent.dart';
import '../version_info.dart';
import 'catalog.dart';

Future<Map<String, String>> resolveSubscriptionIdentityHeaders(
  SubscriptionIdentityOverride? id,
  String? payloadId,
) async {
  // §289 — режим Default (id == null): UA = глобальный override >
  // брендированный; HWID-заголовки из глобального SubscriptionIdentity.
  // Режим Custom (id != null): UA и HWID-заголовки ТОЛЬКО из слепка;
  // глобальные игнорируются. Пустой UA в слепке → брендированный дефолт.
  final String effectiveUa;
  final Map<String, String> idHeaders;
  if (id != null) {
    effectiveUa = id.userAgent.isNotEmpty
        ? id.userAgent
        : resolveSubscriptionUserAgent();
    idHeaders = SubscriptionIdentity.headersFrom(
      sendHwid: id.sendHwid,
      hwid: id.hwid,
      deviceOs: id.deviceOs,
      verOs: id.verOs,
      deviceModel: id.deviceModel,
    );
  } else {
    final override = SubscriptionIdentity.userAgentOverride;
    effectiveUa = override.isNotEmpty
        ? override
        : resolveSubscriptionUserAgent();
    idHeaders = SubscriptionIdentity.fetchHeaders();
  }
  final profileHeaders = <String, String>{
    'User-Agent': effectiveUa,
    ...idHeaders,
  };
  if (payloadId != null) {
    final catalog = await PayloadCatalogStore.instance.load();
    final adapter = catalog.payloads[payloadId];
    if (adapter == null) {
      throw const FormatException('Community adapter is unavailable');
    }
    final profile = id ?? SubscriptionIdentity.snapshotGlobal();
    final includeDevice = profile.sendHwid && profile.hwid.isNotEmpty;
    // Do not hand device values to templates when the user opted out. Even
    // User-Agent may contain placeholders; discarded headers need not render.
    final adapterHeaders = adapter.renderHeaders({
      if (includeDevice) ...{
        'hwid_md5_32': profile.hwid,
        'hwid_uuid': profile.hwid,
        'device_model': profile.deviceModel,
        'device_os': profile.deviceOs,
        'ver_os': profile.verOs,
        'android_ver': profile.verOs,
        'locale': Platform.localeName,
        'timezone': DateTime.now().timeZoneName,
      },
      'app_version': VersionInfo.I.version,
      'app_build': VersionInfo.I.buildNumber,
    }, includeDeviceHeaders: includeDevice);
    if (includeDevice) {
      // A payload can request the profile identifier, but cannot replace it.
      if (adapterHeaders.containsKey('x-hwid')) {
        adapterHeaders['x-hwid'] = profile.hwid;
      }
      final overrides = id == null
          ? {
              'x-device-os': SubscriptionIdentity.deviceOsOverride,
              'x-ver-os': SubscriptionIdentity.verOsOverride,
              'x-device-model': SubscriptionIdentity.deviceModelOverride,
            }
          : {
              'x-device-os': profile.deviceOs,
              'x-ver-os': profile.verOs,
              'x-device-model': profile.deviceModel,
            };
      adapterHeaders.addEntries(
        overrides.entries.where((e) => e.value.isNotEmpty),
      );
    }
    if (profile.userAgent.isNotEmpty) {
      adapterHeaders['User-Agent'] = profile.userAgent;
    }
    profileHeaders.addAll(adapterHeaders);
  }
  if (profileHeaders.values.any((value) => !isIdentityHeaderValue(value))) {
    throw const FormatException('Invalid device profile header');
  }
  return profileHeaders;
}

Future<SubscriptionIdentityOverride> transferableSubscriptionProfile(
  SubscriptionIdentityOverride? identity,
  String? payloadId,
) async {
  final profile = identity ?? SubscriptionIdentity.snapshotGlobal();
  final headers = await resolveSubscriptionIdentityHeaders(identity, payloadId);
  return profile.copyWith(
    userAgent: headers['User-Agent'],
    hwid: headers['x-hwid'],
    deviceOs: headers['x-device-os'],
    verOs: headers['x-ver-os'],
    deviceModel: headers['x-device-model'],
  );
}

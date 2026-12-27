import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/controllers/home_controller.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';
import 'package:lxbox/ui/app_brand.dart';
import 'package:lxbox/vpn/platform_channels.dart';

void main() {
  test('MonetBox display name does not change app or OTA identities', () {
    expect(kAppName, 'MonetBox');
    expect(PlatformChannels.packageName, 'com.leadaxe.lxbox');
    expect(githubOtaRepository, 'quiitar/MonetBox');
    expect(
      HomeController.notificationLines(
        routeFinal: null,
        selectedGroup: null,
        activeInGroup: null,
        directionLabels: const {},
      ).title,
      kAppName,
    );
    expect(
      HomeController.notificationLines(
        routeFinal: 'vpn-1',
        selectedGroup: 'vpn-1',
        activeInGroup: 'Tallinn',
        directionLabels: const {'vpn-1': 'VPN'},
      ),
      (title: '$kAppName [final = VPN]', text: 'VPN: Tallinn'),
    );
  });

  test('native foreground and automation labels agree with display name', () {
    final directory = 'android/app/src/main/res';
    final main = File('$directory/values/strings.xml').readAsStringSync();
    expect(
      main,
      contains(
        '<string name="app_name" translatable="false">$kAppName</string>',
      ),
    );
    for (final tag in ['values', 'values-ru', 'values-zh']) {
      final xml = File('$directory/$tag/strings.xml').readAsStringSync();
      for (final key in [
        'qc_first_open',
        'label_plugin_start',
        'assistant_open_app_title',
      ]) {
        final label = RegExp(
          '<string name="$key">([^<]+)</string>',
        ).firstMatch(xml)?.group(1);
        expect(label, contains(kAppName), reason: '$tag/$key');
      }
    }
  });
}

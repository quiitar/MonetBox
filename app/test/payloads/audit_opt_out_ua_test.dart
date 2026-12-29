// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:lxbox/services/payloads/catalog.dart';
import 'package:lxbox/services/subscription/sources.dart';
import 'package:lxbox/models/server_list.dart';
class FakePath extends PathProviderPlatform with MockPlatformInterfaceMixin {
  FakePath(this.root); final String root;
  @override Future<String?> getApplicationSupportPath() async => root;
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('opt-out must also suppress device substitutions within adapter User-Agent', () async {
    final dir=await Directory.systemTemp.createTemp('payload-opt-out-');
    final previous=PathProviderPlatform.instance;
    addTearDown(() async {PathProviderPlatform.instance=previous; await dir.delete(recursive:true);});
    PathProviderPlatform.instance=FakePath(dir.path);
    final data=jsonDecode(await rootBundle.loadString(communityPayloadAsset)) as Map<String,dynamic>;
    final first=(data['payloads'] as List).first as Map<String,dynamic>;
    (first['request']['headers'] as Map<String,dynamic>)['User-Agent']='Happ/1.0 {{hwid_md5_32}} {{device_model}}';
    final body=jsonEncode(data);
    expect(PayloadCatalog.parse(utf8.encode(body)).payloads['forward-vpn'],isNotNull);
    await File('${dir.path}/community_payloads.json').writeAsString(body);
    final client=MockClient((request) async {
      expect(request.headers['x-hwid'], isNull);
      expect(request.headers['x-device-model'],isNull);
      expect(request.headers['user-agent'], isNot(contains('audit-hwid')));
      expect(request.headers['user-agent'],isNot(contains('audit-model')));
      return http.Response('body',200);
    });
    await fetchRaw(const UrlSource('https://audit.invalid/sub',payloadId:'forward-vpn',identity:SubscriptionIdentityOverride(sendHwid:false,hwid:'audit-hwid',deviceModel:'audit-model')),client:client);
  });
}

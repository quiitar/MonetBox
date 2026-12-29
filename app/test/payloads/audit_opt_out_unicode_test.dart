import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lxbox/models/server_list.dart';
import 'package:lxbox/services/subscription/sources.dart';
void main(){TestWidgetsFlutterBinding.ensureInitialized();test('opt-out ignores non-Latin device model before rendering adapter metadata',()async{var sent=false; final client=MockClient((request)async{sent=true; expect(request.headers['x-hwid'],isNull); expect(request.headers['x-device-model'],isNull); expect(request.headers['user-agent'],'Happ/3.8.0/android'); return http.Response('body',200);}); await fetchRaw(const UrlSource('https://audit.invalid/sub', payloadId:'happ-android', identity:SubscriptionIdentityOverride(sendHwid:false,hwid:'stored-id',deviceModel:'型号')),client:client);expect(sent,isTrue);});}

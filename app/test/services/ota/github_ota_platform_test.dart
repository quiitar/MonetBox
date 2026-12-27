import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/ota/github_ota_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Android OTA queries ABIs on the existing installer wire', () async {
    // Match Kotlin's wire independently of the Dart constant under test.
    const wire = MethodChannel('com.leadaxe.lxbox/ota');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(wire, (call) async {
      expect(call.method, 'supportedAbis');
      return ['arm64-v8a', 'armeabi-v7a'];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(wire, null));

    expect(await const AndroidOtaPlatform().supportedAbis(), [
      'arm64-v8a',
      'armeabi-v7a',
    ]);
  });
}

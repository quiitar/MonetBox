import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/version_info.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'test_globals.dart';

void _mock(PackageInfo info) => PackageInfo.setMockInitialValues(
  appName: info.appName,
  packageName: info.packageName,
  version: info.version,
  buildNumber: info.buildNumber,
  buildSignature: info.buildSignature,
  installerStore: info.installerStore,
  installTime: info.installTime,
  updateTime: info.updateTime,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  captureTestGlobals();

  test(
    'file boundary drops the previously initialized version fixture',
    () async {
      PackageInfo? prior;
      try {
        prior = await PackageInfo.fromPlatform();
      } catch (_) {
        // No PackageInfo plugin in an isolated widget test.
      }
      addTearDown(() {
        // Restore existing metadata, or the neutral unsupported-platform
        // fallback if no plugin was previously available.
        _mock(
          prior ??
              PackageInfo(
                appName: '',
                packageName: '',
                version: '0.0.0',
                buildNumber: '0',
                buildSignature: '',
              ),
        );
        resetTestGlobals();
      });

      resetTestGlobals();
      _mock(
        PackageInfo(
          appName: 'MonetBox',
          packageName: 'com.leadaxe.lxbox',
          version: '2.27.6-rc.2',
          buildNumber: '22706020',
          buildSignature: '',
        ),
      );
      await VersionInfo.I.init();
      expect(VersionInfo.I.versionAndBuild, '2.27.6-rc.2+22706020');

      _mock(
        PackageInfo(
          appName: 'MonetBox',
          packageName: 'com.leadaxe.lxbox',
          version: '2.27.3',
          buildNumber: '22703502',
          buildSignature: '',
        ),
      );
      // A changed PackageInfo alone must not alter an initialized app runtime.
      await VersionInfo.I.init();
      expect(VersionInfo.I.versionAndBuild, '2.27.6-rc.2+22706020');

      resetTestGlobals();
      expect(VersionInfo.I.versionAndBuild, '0.0.0+0');
      await VersionInfo.I.init();
      expect(VersionInfo.I.versionAndBuild, '2.27.3+22703502');
    },
  );
}

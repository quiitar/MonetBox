import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';
import 'package:lxbox/services/update_checker.dart';
import 'package:lxbox/widgets/updates/release_update_actions.dart';

void main() {
  const tag = 'v2.28.0';
  const name = 'LxBox-$tag-arm64-v8a.apk';
  late UpdateInfo release;

  setUp(() {
    final page = githubOtaReleasePage(tag);
    release = UpdateInfo(
      tag: tag,
      name: tag,
      htmlUrl: page,
      ota: GitHubOtaRelease.parse({
        'tag_name': tag,
        'html_url': page,
        'draft': false,
        'prerelease': false,
        'assets': [
          {
            'name': name,
            'state': 'uploaded',
            'size': 512,
            'browser_download_url': '$githubOtaReleases/download/$tag/$name',
            'digest': 'sha256:${'a' * 64}',
          },
        ],
      }),
    );
  });

  tearDown(() {
    InstallSourceResolver.resetForTest();
  });

  Future<void> pump(WidgetTester tester, UpdateInfo info) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: ReleaseUpdateActions(info: info),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows download and browser fallback at 320 dp and 1.7×', (
    tester,
  ) async {
    await pump(tester, release);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(TextButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('store installations do not show GitHub download', (
    tester,
  ) async {
    InstallSourceResolver.setForTest(InstallSource.play);
    await pump(tester, release);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('cached release info cannot enable APK download', (tester) async {
    await pump(
      tester,
      UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
    );
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsOneWidget);
  });
}

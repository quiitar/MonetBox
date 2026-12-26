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

  Future<void> pump(
    WidgetTester tester,
    UpdateInfo info, {
    VoidCallback? onCheckAgain,
    bool checking = false,
  }) async {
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
              child: ReleaseUpdateActions(
                info: info,
                onCheckAgain: onCheckAgain,
                checking: checking,
              ),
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

  testWidgets('a fresh release keeps download primary and recheck secondary', (
    tester,
  ) async {
    var checks = 0;
    await pump(tester, release, onCheckAgain: () => checks++);
    expect(find.widgetWithText(FilledButton, 'Download APK'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Check now'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Check now'));
    expect(checks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cached release lets the user check again instead of downloading',
    (tester) async {
      var checks = 0;
      await pump(
        tester,
        UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
        onCheckAgain: () => checks++,
      );
      expect(find.widgetWithText(FilledButton, 'Check now'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'View release'), findsOneWidget);
      expect(find.text('Download APK'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Check now'));
      expect(checks, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion settles during a release metadata refresh', (
    tester,
  ) async {
    await pump(
      tester,
      UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
      onCheckAgain: () {},
      checking: true,
    );
    final control = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Checking…'),
    );
    expect(control.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}

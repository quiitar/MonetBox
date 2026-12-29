import 'package:flutter/material.dart';
import '../ui/app_brand.dart';
import '../widgets/expressive/expressive_widgets.dart';

import '../services/install_source.dart';
import '../services/project_links.dart';
import '../services/url_launcher.dart' as ul;
import '../services/version_info.dart';
import '../vpn/box_vpn_client.dart';
import '../services/l10n/locale_controller.dart';
import '../widgets/safe_bottom.dart';
import 'app_settings_screen/widgets/update_status_row.dart';
import 'changelog_screen.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  // §362 — адреса живут в общем слое `ProjectLinks` (единственный источник:
  // раньше копии лежали здесь, в automation_tab и update_checker). Локальные
  // алиасы оставлены для читаемости call-site'ов ниже.
  static const _repoUrl = ProjectLinks.forkRepo;
  static const _upstreamRepoUrl = ProjectLinks.repo;
  static const _singboxUpstreamUrl = ProjectLinks.singboxUpstream;
  static const _singboxLauncherUrl = ProjectLinks.launcher;

  // §361 — руководство пользователя на языке интерфейса. Пара RU/EN держится
  // синхронной CI-проверкой парности (tool/docs/parity_check.dart), поэтому
  // разделы в обеих версиях одни и те же. Ветка `main` (как у AUTOMATION.md в
  // automation_tab): в APK попадает релизный код, а релиз — это merge в main,
  // который принесёт туда и оба файла гайда.
  //
  // ВАЖНО при бэкпорте/hotfix-сборке из develop: USER_GUIDE.md (EN) создан в
  // §360-цикле и в main появится только со следующим релизом. Сборка этого
  // экрана из ветки, ещё не влитой в main, даст 404 по EN-ссылке — проверять
  // `curl -o /dev/null -w '%{http_code}'` по обоим URL перед выкладкой.
  static const guideUrlEn = ProjectLinks.guideEn;
  static const guideUrlRu = ProjectLinks.guideRu;

  /// Ссылка на руководство под язык интерфейса. Незнакомый тег (язык, для
  /// которого гайда ещё нет) → английская версия, а не 404.
  @visibleForTesting
  static String guideUrlFor(String tag) => ProjectLinks.guideFor(tag);

  /// Текущий язык интерфейса: `effectiveTag` уже разрешён до 'en'/'ru' и
  /// учитывает выбор System default.
  static String get _guideUrl =>
      guideUrlFor(LocaleController.I.effectiveTag);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: ExpressiveTopBar(title: Text(getLocalText.s("About"))),
      body: ListView(
        padding: const EdgeInsets.all(16).withSafeBottom(context),
        children: [
          Center(
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    'assets/icons/app_icon.png',
                    width: 72,
                    height: 72,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  // l10n-exempt: app name
                  kAppName,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  // l10n-exempt: version literal, no translatable words
                  'v${VersionInfo.I.version}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 2),
                // §390 — канал установки. Полезен в багрепортах: от него
                // зависят и подпись APK, и адрес обновления.
                Text(
                  getLocalText.s(
                      "Installed from %s", InstallSourceResolver.current.label),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            child: UpdateStatusRow(showInstalledVersion: false, showHeading: true),
          ),
          const SizedBox(height: 8),
          const ChangelogEntry(key: ValueKey('about-changelog-entry')),
          const SizedBox(height: 8),
          const _SourcesCard(),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(getLocalText.s("User guide")),
                  subtitle: Text(getLocalText.s(
                      "How it works: directions, rules, DNS, detour, recipes")),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => ul.UrlLauncher.open(_guideUrl),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.code),
                  title: Text(getLocalText.s("Source Code")),
                  subtitle: const Text(_repoUrl),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => ul.UrlLauncher.open(_repoUrl),
                ),
                const Divider(height: 1),
                // VPN core version — runtime через `Libbox.version()` (вызов
                // из `BoxVpnClient.getCoreVersion`). Подгружается лениво:
                // первый paint показывает "loading", FutureBuilder заменит на
                // значение когда native ответит. Tap — открывает upstream
                // GitHub репо.
                FutureBuilder<String>(
                  future: BoxVpnClient.I.getCoreVersion(),
                  builder: (ctx, snap) {
                    final v = (snap.data ?? '').trim();
                    final subtitle = switch (snap.connectionState) {
                      ConnectionState.waiting => getLocalText.s("Loading…"),
                      _ when v.isEmpty =>
                        getLocalText.s("sing-box (version unknown)"),
                      _ => getLocalText.s("sing-box %s · via libbox", v),
                    };
                    return ListTile(
                      leading: const Icon(Icons.architecture),
                      title: Text(getLocalText.s("VPN core")),
                      subtitle: Text(subtitle),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => ul.UrlLauncher.open(_singboxUpstreamUrl),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            getLocalText.s("Credits"),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.code),
                  // l10n-exempt: upstream project name, not the app brand
                  title: const Text('L×Box'),
                  subtitle: Text(getLocalText.s("Upstream project")),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => ul.UrlLauncher.open(_upstreamRepoUrl),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  // l10n-exempt: project name
                  title: const Text('singbox-launcher'),
                  subtitle: Text(getLocalText.s("Config wizard and parser reference")),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => ul.UrlLauncher.open(_singboxLauncherUrl),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            getLocalText.s("Tech Stack"),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: const [
              // l10n-exempt: technology name
              Chip(label: Text('Flutter')),
              // l10n-exempt: technology name
              Chip(label: Text('Dart')),
              // l10n-exempt: technology name
              Chip(label: Text('sing-box')),
              // l10n-exempt: technology name
              Chip(label: Text('libbox')),
              // l10n-exempt: technology name
              Chip(label: Text('CommandClient')),
              // l10n-exempt: technology name
              Chip(label: Text('Material 3')),
            ],
          ),
        ],
      ),
    );
  }
}

/// MonetBox is distributed via GitHub. Keep detected provenance and the
/// installed channel’s updater independent of the offered download link.
class _SourcesCard extends StatelessWidget {
  const _SourcesCard();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final installedHere = InstallSourceResolver.current == InstallSource.github;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              getLocalText.s("Installation sources"),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(InstallSource.github.label),
            subtitle: installedHere
                ? Text(getLocalText.s("Installed from here"))
                : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (installedHere)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.check, size: 18, color: cs.primary),
                  ),
                const Icon(Icons.open_in_new, size: 18),
              ],
            ),
            onTap: () => ul.UrlLauncher.open(InstallSource.github.pageUrl),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Text(
              getLocalText.s(
                  "Builds from different sources may use different signing keys and cannot be installed over each other if signatures differ. Back up your settings before changing sources."),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

# Contributing to MonetBox

**English** · [Русский](#как-участвовать) · [简体中文](#如何参与)

MonetBox is a fork of [L×Box](https://github.com/Leadaxe/LxBox). Contributions to this fork are welcome in English, Russian or Simplified Chinese.

For a subscription adapter, use the [Community Payloads contribution guide](https://github.com/quiitar/community-payloads/blob/main/CONTRIBUTING.md). For a preview-format theme, see [Community Themes](https://github.com/quiitar/community-themes/blob/main/CONTRIBUTING.md).

## Report an issue

- Use this repository's [Issues](https://github.com/quiitar/MonetBox/issues), if available, for reproducible bugs and feature requests. Search for existing reports first.
- Include the exact app version or commit, Android version, installation source, steps to reproduce, and expected versus actual behavior. Use sanitized screenshots or a minimal example with dummy data.
- Never post real subscription links, proxy credentials, access tokens, private keys, HWID values, IP addresses, or unredacted logs. For a security vulnerability, follow the [security policy](SECURITY.md) instead of opening a public issue.

## Make a change

1. Start from the fork's current development branch, or the branch requested for the change. Keep one focused change per pull request and explain why it is needed.
2. Follow the [build guide](docs/BUILD.md), [development guide](docs/DEVELOPMENT_GUIDE.md), and [localization guide](docs/l10n.md). The inherited upstream branch and release procedures do not authorize publishing a fork release.
3. For Flutter changes, run `flutter pub get --enforce-lockfile`, `flutter analyze`, and the relevant `flutter test` suites from `app/`. Add or update tests for changes in behavior. For UI changes, include screenshots and check small screens, large text, light/dark themes and reduced motion where applicable.
4. Open a pull request against the agreed branch. List the tests you ran and any outstanding limitations. Retain the upstream attribution and license notices and include no unrelated generated files or secrets.

The project is licensed under [GPL-3.0](LICENSE); see [third-party licenses](LICENSING.md). Changes intended for the upstream L×Box client or [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) core should follow their own contribution processes.

---

# Как участвовать

[English](#contributing-to-monetbox) · **Русский** · [简体中文](#如何参与)

MonetBox — форк [L×Box](https://github.com/Leadaxe/LxBox). Обсуждать изменения можно на русском, английском и упрощённом китайском языках.

Адаптеры подписок принимаются в отдельном репозитории. См. [руководство Community Payloads](https://github.com/quiitar/community-payloads/blob/main/CONTRIBUTING.ru.md). Для тем в предварительном формате: [Community Themes](https://github.com/quiitar/community-themes/blob/main/docs/CONTRIBUTING.ru.md).

## Сообщить о проблеме

- Используйте [Issues этого репозитория](https://github.com/quiitar/MonetBox/issues), если раздел доступен, для воспроизводимых ошибок и предложений. Сначала проверьте, нет ли похожего обращения.
- Укажите точную версию приложения или коммит, версию Android, источник установки, шаги воспроизведения, ожидаемое и фактическое поведение. Прикладывайте только обезличенные скриншоты или примеры с вымышленными данными.
- Не публикуйте настоящие ссылки на подписки, данные доступа к прокси, токены, приватные ключи, значения HWID, IP-адреса и логи без предварительной очистки. Уязвимости сообщайте приватно по [политике безопасности](SECURITY.md).

## Предложить изменение

1. Начинайте от текущей ветки разработки форка или ветки, согласованной для задачи. Один pull request — одно цельное изменение с объяснением причины.
2. Ознакомьтесь с [руководством по сборке](docs/BUILD.md), [руководством разработчика](docs/DEVELOPMENT_GUIDE.md) и [локализацией](docs/l10n.md). Унаследованные правила веток и релизов upstream не дают разрешения публиковать релиз форка.
3. Для Flutter-изменений из каталога `app/` выполните `flutter pub get --enforce-lockfile`, `flutter analyze` и соответствующие тесты `flutter test`. Добавьте тесты для нового поведения. Для UI приложите скриншоты и проверьте узкие экраны, крупный шрифт, светлую и тёмную темы, отключение анимаций, где это применимо.
4. Откройте pull request в согласованную ветку, перечислите результаты проверок и оставшиеся ограничения. Сохраните авторство и уведомления о лицензиях; не добавляйте посторонние сгенерированные файлы и секреты.

Проект распространяется по [GPL-3.0](LICENSE); см. [лицензии сторонних компонентов](LICENSING.md). Изменения для upstream L×Box или ядра [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) следует обсуждать в соответствующих проектах.


---

# 如何参与

[English](#contributing-to-monetbox) · [Русский](#как-участвовать) · **简体中文**

MonetBox 基于 [L×Box](https://github.com/Leadaxe/LxBox)。欢迎使用英语、俄语或简体中文参与本项目。

如需提交订阅适配器，请参阅 [Community Payloads 贡献指南](https://github.com/quiitar/community-payloads/blob/main/CONTRIBUTING.zh-CN.md)。如需提交预览格式主题，请参阅 [Community Themes](https://github.com/quiitar/community-themes/blob/main/docs/CONTRIBUTING.zh-CN.md)。

## 报告问题

- 如果本仓库的 [Issues](https://github.com/quiitar/MonetBox/issues) 已启用，可在此提交可复现的问题和功能建议。提交前请先搜索已有报告。
- 请注明准确的应用版本或提交编号、Android 版本、安装来源、复现步骤、预期行为与实际行为。仅使用经过脱敏的截图或包含虚构数据的最小示例。
- 请勿公开真实订阅链接、代理凭据、访问令牌、私钥、HWID、IP 地址或未脱敏的日志。安全漏洞应通过[安全政策](SECURITY.md)指定的私密渠道报告，而非提交公开 Issue。

## 提交修改

1. 从本项目当前的开发分支或为任务指定的分支开始。每个 Pull Request 聚焦一项改动，并说明修改原因。
2. 遵循[构建指南](docs/BUILD.md)、[开发指南](docs/DEVELOPMENT_GUIDE.md)及[本地化指南](docs/l10n.md)。继承自上游的分支和发布流程并不代表获得了发布本项目版本的许可。
3. 修改 Flutter 代码时，在 `app/` 目录执行 `flutter pub get --enforce-lockfile`、`flutter analyze` 及相应的 `flutter test` 测试。为新增行为补充测试。涉及界面时请附截图，并检查窄屏、大字号、浅色与深色主题以及减少动画的设置。
4. 向约定的分支提交 Pull Request，列出已执行的测试与尚存的限制。保留上游署名和许可证声明，不要提交无关的生成文件或机密信息。

本项目采用 [GPL-3.0](LICENSE) 许可证；参阅[第三方许可证](LICENSING.md)。如修改针对上游 L×Box 客户端或 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) 核心，请遵循各自的贡献流程。

# Contributing to MonetBox

[Русская версия](#как-участвовать)

MonetBox is a fork of [L×Box](https://github.com/Leadaxe/LxBox). Contributions to this fork are welcome in English or Russian.

For a subscription adapter, use the [Community Payloads contribution guide](https://github.com/quiitar/community-payloads/blob/main/CONTRIBUTING.md).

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

MonetBox — форк [L×Box](https://github.com/Leadaxe/LxBox). Обсуждать изменения можно на русском и английском языках.

Адаптеры подписок принимаются в отдельном репозитории. См. [руководство Community Payloads](https://github.com/quiitar/community-payloads/blob/main/CONTRIBUTING.md#как-добавить-адаптер).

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

# Security policy

[Русская версия](#политика-безопасности)

## Reporting a vulnerability

Please **do not** disclose a suspected vulnerability or any secrets in a public issue, pull request, discussion, comment, or attachment.

For MonetBox (the [quiitar/MonetBox fork](https://github.com/quiitar/MonetBox)), use GitHub's [private vulnerability reporting form](https://github.com/quiitar/MonetBox/security/advisories/new) if it is enabled. If it is unavailable, ask the fork maintainer for a private reporting channel through a verified private contact you already have; do not post the details publicly to request contact. This policy does not guarantee that private reporting is enabled.

A useful private report includes:

- The affected MonetBox version or commit, installation source, Android version and device model.
- The affected feature, prerequisites, minimal reproduction steps, expected behavior, and observed security impact.
- A minimal, sanitized example or proof of concept when applicable.

Do not send real subscription URLs, authentication tokens, private keys, passwords, HWID/unique device identifiers, server IP addresses, complete backups, or unredacted logs. Use dummy data or clearly redacted excerpts even in a private report.

Please coordinate disclosure privately where possible. There is no guaranteed response time, fix date, or security support schedule for this fork.

## Scope and versions

- MonetBox-specific changes, including its Flutter UI, GitHub updater, subscription handling, credential storage, and VPN integration: report to this fork.
- Defects inherited from [upstream L×Box](https://github.com/Leadaxe/LxBox): follow the [upstream security policy](https://github.com/Leadaxe/LxBox/security/policy).
- Vulnerabilities in the [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) core itself (protocols, transports or DNS engine): follow that project's own private security reporting process.

If you cannot distinguish an app integration issue from an upstream or core defect, describe the affected component in a private report without disclosing secrets. The inherited [security model](docs/SECURITY.md) documents the original architecture and protections; it is not an independent security audit of the fork.

Consult this fork's [releases](https://github.com/quiitar/MonetBox/releases) and [security advisories](https://github.com/quiitar/MonetBox/security/advisories) for published builds and disclosed fixes. Beta builds are under development; no long-term maintenance or security-fix coverage is guaranteed. Upstream releases, store builds and release schedules are separate from MonetBox.

---

# Политика безопасности

## Как сообщить об уязвимости

**Не раскрывайте** возможную уязвимость и секреты в публичных issues, pull requests, обсуждениях, комментариях или вложениях.

Для MonetBox ([форк quiitar/MonetBox](https://github.com/quiitar/MonetBox)) используйте [приватную форму GitHub для сообщения об уязвимости](https://github.com/quiitar/MonetBox/security/advisories/new), если она включена. Если форма недоступна, запросите у сопровождающего форк приватный канал через уже известный вам проверенный приватный контакт. Не публикуйте детали уязвимости ради поиска контакта. Эта политика не гарантирует, что приватная форма включена.

В приватном отчёте полезно указать:

- Затронутую версию MonetBox или коммит, источник установки, версию Android и модель устройства.
- Затронутую функцию, необходимые условия, минимальные шаги воспроизведения, ожидаемое поведение и наблюдаемые последствия для безопасности.
- Минимальный обезличенный пример или демонстрацию проблемы, если это применимо.

Не отправляйте реальные ссылки на подписки, токены доступа, приватные ключи, пароли, HWID и уникальные идентификаторы устройств, IP-адреса серверов, полные резервные копии или логи без предварительной очистки. Используйте вымышленные данные или обезличенные фрагменты даже в приватных отчётах.

По возможности согласуйте раскрытие уязвимости приватно. Фиксированных сроков ответа, исправления и графика поддержки безопасности форка нет.

## Область и версии

- Изменения в MonetBox, включая Flutter-интерфейс, обновления через GitHub, обработку подписок, хранение учётных данных и интеграцию VPN: сообщайте в этот форк.
- Унаследованные проблемы [upstream L×Box](https://github.com/Leadaxe/LxBox): используйте [политику безопасности upstream](https://github.com/Leadaxe/LxBox/security/policy).
- Уязвимости самого ядра [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) (протоколы, транспорты, DNS-движок): следуйте приватному процессу сообщения об уязвимостях этого проекта.

Если неясно, находится ли проблема в интеграции приложения, upstream или ядре, опишите затронутый компонент в приватном отчёте без секретов. Унаследованная [модель безопасности](docs/SECURITY.ru.md) описывает исходную архитектуру и реализованные защиты, но не является независимым аудитом форка.

Информация об опубликованных сборках и раскрытых исправлениях находится в [релизах](https://github.com/quiitar/MonetBox/releases) и [рекомендациях по безопасности](https://github.com/quiitar/MonetBox/security/advisories) этого форка. Бета-сборки находятся в разработке; долгосрочная поддержка и регулярное исправление уязвимостей не гарантируются. Релизы, сборки в магазинах и график обновлений upstream не относятся к MonetBox.

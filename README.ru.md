<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="104" height="104" alt="MonetBox">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>VPN- и прокси-клиент для Android</strong></p>
<p align="center">Подключайтесь к VPN, управляйте подписками и настраивайте маршрутизацию. На базе sing-box-lx.</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
</p>

<p align="center"><a href="README.md">English</a> · <b>Русский</b> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases">Релизы и APK</a></strong> · <a href="docs/USER_GUIDE.ru.md">Руководство</a> · <a href="https://github.com/quiitar/community-payloads">Пайлоады сообщества</a></p>

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="30%" alt="Главный экран VPN">
  <img src="docs/screenshots/beta/servers.png" width="30%" alt="Серверы и подписки">
  <img src="docs/screenshots/beta/settings.png" width="30%" alt="Оформление и настройки">
</p>

## Возможности

- **Подключение в одно касание.** Выбирайте сервер вручную или автоматически, отслеживайте статус, задержку и трафик прямо на главной.
- **Управление подписками.** Импортируйте совместимые ссылки, обновляйте подписки и следите за лимитами и сроком действия.
- **Настройка под себя.** Первый запуск с предпросмотром, Material 3 Expressive, динамические цвета Android, шесть акцентных палитр, светлая, тёмная и чёрная AMOLED-темы.
- **Контроль подключения.** Раздельное туннелирование по приложениям, правила маршрутизации, DNS, цепочки соединений, балансировка и диагностика.
- **Адаптеры сообщества.** Готовые адаптеры подписок (включая Forward VPN и Happ) и возможность предложить свои в [каталоге community-payloads](https://github.com/quiitar/community-payloads). В настройках доступен перенос профиля HWID.
- **Поддержка протоколов.** VLESS (REALITY и XHTTP), WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks и [другие](docs/PROTOCOLS.md).

Интерфейс доступен на русском, английском и упрощённом китайском языках и учитывает системный режим уменьшенного движения.

## Интерфейс в движении

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="46%" alt="Анимация нижней панели">
  <img src="docs/screenshots/beta/connection.gif" width="46%" alt="Анимация подключения VPN">
</p>

*На скриншотах и анимациях используются демонстрационные данные.*

## Установка и обновления

1. Откройте [GitHub Releases](https://github.com/quiitar/MonetBox/releases) и выберите доступный APK для своего устройства.
2. Для повседневного использования выбирайте стабильный релиз, для тестирования новых функций — предварительную версию с пометкой prerelease.
3. В разделе **Настройки → Обновления** проверяйте новые версии. В поддерживаемых GitHub-сборках можно включить или отключить получение бета-обновлений.

Перед передачей APK установщику Android клиент проверяет SHA-256, пакет, версию и подпись. Установка требует подтверждения. Если прежняя сборка подписана другим ключом, перед заменой сохраните настройки, подписки и при необходимости профиль HWID в файлах вне приложения.

[Руководство по обновлениям](docs/GITHUB_OTA.md)

## Документация и участие в проекте

| Пользователям | Разработчикам |
| --- | --- |
| [Руководство пользователя](docs/USER_GUIDE.ru.md) | [Инструкция по сборке](docs/BUILD.md) |
| [Расширенное руководство](docs/ADVANCED_USER_GUIDE.ru.md) | [Руководство разработчика](docs/DEVELOPMENT_GUIDE.md) |
| [Диагностика сети](docs/DIAGNOSTICS.md) | [Архитектура](docs/ARCHITECTURE.md) |
| [Модель безопасности](docs/SECURITY.ru.md) | [Участие в проекте](CONTRIBUTING.md) |
| [Перенос настроек](docs/MIGRATION.ru.md) | [Результаты сборок и тестов](https://github.com/quiitar/MonetBox/actions) |

Предварительные изменения доступны в [ветке beta](https://github.com/quiitar/MonetBox/tree/beta).

## Авторы и лицензия

MonetBox основан на [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) и ядре [sing-box-lx](https://github.com/Leadaxe/sing-box-lx). Спасибо авторам и участникам этих проектов.

Распространяется под лицензией [GNU GPL v3.0](LICENSE). Лицензии сторонних компонентов и сведения об авторах: [LICENSING.md](LICENSING.md).

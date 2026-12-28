<h1 align="center"><img src="docs/branding/readme-cover.png" width="100%" alt="MonetBox"></h1>

<p align="center"><strong>Настраиваемый клиент для VPN, прокси и подписок на Android.</strong></p>
<p align="center"><a href="README.md">English</a> · <strong>Русский</strong> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><strong><a href="https://github.com/quiitar/MonetBox/releases/latest">Скачать стабильный APK</a></strong> · <a href="https://github.com/quiitar/MonetBox/releases">Все релизы</a> · <a href="docs/QUICK_START.ru.md">Быстрый старт</a> · <a href="https://github.com/quiitar/community-payloads">Каталог адаптеров</a> · <a href="https://github.com/quiitar/community-themes">Темы сообщества (предварительный формат)</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Android-7.0%2B-44785D?style=flat-square" alt="Android 7.0+">
  <img src="https://img.shields.io/badge/Material_3-Expressive-BE715C?style=flat-square" alt="Material 3 Expressive">
  <a href="https://github.com/quiitar/MonetBox/releases/latest"><img src="https://img.shields.io/github/v/release/quiitar/MonetBox?style=flat-square&amp;color=925A47" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-6A5147?style=flat-square" alt="GPL-3.0"></a>
</p>

## Интерфейс

<p align="center">
  <a href="docs/screenshots/beta/home.png"><img src="docs/screenshots/beta/home.png" width="30%" alt="Главная с состоянием VPN, трафиком и выбором сервера"></a>
  <a href="docs/screenshots/beta/servers.png"><img src="docs/screenshots/beta/servers.png" width="30%" alt="Подписки и серверы с лимитами и сроком действия"></a>
  <a href="docs/screenshots/beta/settings.png"><img src="docs/screenshots/beta/settings.png" width="30%" alt="Оформление и настройки приложения"></a>
</p>

*На скриншотах и анимациях используются демонстрационные данные.*

<details>
<summary>Посмотреть интерфейс в движении</summary>

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="44%" alt="Анимация нижней панели навигации">
  <img src="docs/screenshots/beta/connection.gif" width="44%" alt="Анимация подключения VPN">
</p>

</details>

## Быстрый старт

1. Откройте [последний стабильный релиз](https://github.com/quiitar/MonetBox/releases/latest) и скачайте APK из раздела **Assets**. Для большинства современных телефонов подходит `arm64-v8a`. Если не знаете архитектуру устройства, выберите `universal`.
2. В разделе **Серверы** добавьте URL подписки или совместимую ссылку на сервер. Если провайдер требует профиль определённого клиента, выберите [адаптер сообщества](https://github.com/quiitar/community-payloads).
3. Вернитесь на главную, запустите подключение и подтвердите запрос Android на VPN. Сервер можно выбрать вручную или доверить выбор приложению.

[Обновления и проверка подписи](docs/GITHUB_OTA.md) · [Перенос настроек и резервные копии](docs/MIGRATION.ru.md)

## Возможности

| Функция | Что можно делать |
| --- | --- |
| Главный экран | Выбирать сервер вручную или автоматически, видеть состояние подключения, задержку и трафик. |
| Подписки | Обновлять списки серверов, следить за трафиком и сроком действия, переносить профили устройств для совместимых адаптеров. |
| Material 3 Expressive | Использовать системные цвета Android, шесть акцентных палитр, светлую, тёмную или AMOLED-тему. Приложение учитывает системный режим уменьшенного движения. |
| Управление сетью | Настраивать туннелирование по приложениям, маршрутизацию и DNS. Использовать цепочки соединений, балансировку и диагностику. |
| Протоколы | Подключаться через VLESS с REALITY или XHTTP, WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks и [другие протоколы](docs/PROTOCOLS.md). |

Интерфейс доступен на русском, английском и упрощённом китайском языках.

## Студия тем

Создавайте собственные светлые, тёмные и AMOLED-темы: от цветов и форм до обычных подписей кнопок, навигации и анимаций. Для поддерживаемых действий можно настроить звук и вибрацию, в том числе короткие локальные аудиофайлы, или оставить штатный отклик. Изменения можно проверить в предпросмотре перед применением; звук и вибрация требуют отдельного локального согласия.

В **сборке MonetBox 2.27.4** откройте **Настройки → Внешний вид → Студия тем**. В стабильных APK версии 2.27.3 и более ранних студии нет. В [руководстве по студии тем](docs/THEME_STUDIO.ru.md) описаны доступные настройки и ограничения безопасности. [Галерея сообщества](https://github.com/quiitar/community-themes) по-прежнему показывает примеры предварительного формата v1, а не каталог тем v3 с откликом.

## Документация и участие

| Пользователям | Разработчикам |
| --- | --- |
| [Руководство пользователя](docs/USER_GUIDE.ru.md) | [Инструкция по сборке](docs/BUILD.md) |
| [Расширенные настройки](docs/ADVANCED_USER_GUIDE.ru.md) | [Архитектура](docs/ARCHITECTURE.md) |
| [Диагностика сети](docs/DIAGNOSTICS.md) | [Как участвовать](CONTRIBUTING.md#как-участвовать) |
| [Политика конфиденциальности](docs/PRIVACY_POLICY.ru.md) | [Результаты сборок и тестов](https://github.com/quiitar/MonetBox/actions) |
| [Модель безопасности](docs/SECURITY.ru.md) | [Сообщить об уязвимости](SECURITY.md) |

[Оглавление документации](docs/README.md) · [Разработка в ветке beta](https://github.com/quiitar/MonetBox/tree/beta)

## Проекты MonetBox

<p align="center"><img src="docs/branding/ecosystem.svg" width="100%" alt="MonetBox · Community Payloads · Community Themes"></p>

| Проект | Что внутри |
| --- | --- |
| **MonetBox** | Клиент для Android и стабильные APK. |
| [Community Payloads](https://github.com/quiitar/community-payloads) | Адаптеры HTTP-запросов к подпискам и опубликованный каталог. |
| [Community Themes](https://github.com/quiitar/community-themes) | Галерея примеров и предварительная спецификация переносимых профилей оформления. |

## Авторы и лицензия

MonetBox — форк [L×Box](https://github.com/Leadaxe/LxBox) на базе ядра [sing-box-lx](https://github.com/Leadaxe/sing-box-lx). Спасибо авторам и участникам обоих проектов.

Распространяется под лицензией [GNU GPL v3.0](LICENSE). [Лицензии сторонних компонентов и сведения об авторах](LICENSING.md).

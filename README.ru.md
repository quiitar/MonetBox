<p align="center">
  <img src="docs/branding/monetbox-icon.png" width="112" height="112" alt="MonetBox app icon">
</p>

<h1 align="center">MonetBox</h1>
<p align="center"><strong>VPN- и прокси-клиент для Android</strong></p>
<p align="center">Клиент с открытым кодом для подключений, подписок и маршрутизации на базе <a href="https://github.com/Leadaxe/sing-box-lx">sing-box-lx</a>.</p>

<p align="center">
  <a href="docs/BUILD.md"><img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?style=flat-square&amp;logo=android&amp;logoColor=white" alt="Android 7.0+"></a>
  <img src="https://img.shields.io/badge/Material_3-Expressive-FFBDA5?style=flat-square&amp;labelColor=301A13&amp;color=FFBDA5" alt="Material 3 Expressive">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-8A4B31?style=flat-square" alt="GPL-3.0"></a>
  <a href="https://github.com/quiitar/MonetBox/tree/beta"><img src="https://img.shields.io/badge/Channel-beta_source-8A4B31?style=flat-square" alt="Beta source"></a>
</p>

<p align="center"><a href="README.md">English</a> · <b>Русский</b> · <a href="README.zh-CN.md">简体中文</a></p>
<p align="center"><a href="https://github.com/quiitar/MonetBox/tree/beta">Бета-ветка</a> · <a href="https://github.com/quiitar/MonetBox/releases">Релизы</a> · <a href="docs/USER_GUIDE.ru.md">Руководство</a></p>

> **Бета-версия в исходном коде.** MonetBox (прежнее название L×Box) — независимый форк оригинального проекта [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox). Новый адрес репозитория: [quiitar/MonetBox](https://github.com/quiitar/MonetBox). APK этого форка пока не опубликован. Релизы и версии в магазинах приложений оригинального проекта распространяются отдельно. Новая версия находится в [ветке beta](https://github.com/quiitar/MonetBox/tree/beta); сама главная ветка не является новым бинарным релизом.

<p align="center">
  <img src="docs/screenshots/beta/home.png" width="245" alt="Главная: состояние VPN, трафик и текущий маршрут">
  <img src="docs/screenshots/beta/servers.png" width="245" alt="Серверы: подписки, лимиты трафика, автовыбор и задержка">
  <img src="docs/screenshots/beta/settings.png" width="245" alt="Настройки: оформление, профиль устройства, адаптеры и маршрутизация">
</p>

## Новый интерфейс

- **Главная.** Подключайтесь к VPN, отслеживайте трафик и текущий маршрут, выбирайте сервер прямо с главного экрана.
- **Серверы.** Добавляйте и обновляйте подписки, следите за доступными лимитами и сроком действия, выбирайте сервер вручную или автоматически.
- **Настройки.** Системная, светлая, тёмная и AMOLED-тема, профиль устройства, адаптеры сообщества, раздельное туннелирование и режимы маршрутизации. Инженерные инструменты доступны в разделе «Для продвинутых».

В бета-версии переработана оболочка на основе Material 3 Expressive: динамическая палитра Android, адаптивная вёрстка и плавные прерываемые анимации. Учитывается системная настройка уменьшенного движения. Интерфейс поддерживает русский, английский и упрощённый китайский языки.

<p align="center">
  <img src="docs/screenshots/beta/dock.gif" width="280" alt="Переключение между тремя вкладками новой нижней панели">
  <img src="docs/screenshots/beta/connection.gif" width="280" alt="Анимация VPN-кнопки при подключении и смене состояния">
</p>

*Скриншоты и анимации отрисованы реальными Flutter-виджетами с демонстрационными данными подключения, серверов, трафика и задержки. Это не запись с Android-устройства и не измерение производительности сети.*

## Возможности

- Протоколы исходного проекта: VLESS (REALITY и XHTTP), WireGuard, AmneziaWG, Tailscale, Cloudflare WARP, Shadowsocks и другие.
- Управление подписками и узлами, адаптеры сообщества (включая Forward VPN и Happ), перенос профиля устройства HWID.
- Маршрутизация по приложениям и правилам, настройка DNS, цепочки соединений, балансировка, диагностика и редактор JSON.

Полное описание возможностей: [Поддерживаемые протоколы](docs/PROTOCOLS.md) и [Руководство для продвинутых пользователей](docs/ADVANCED_USER_GUIDE.ru.md).

## Установка и обновления

Когда APK форка будет опубликован, скачать его можно будет в [GitHub Releases этого репозитория](https://github.com/quiitar/MonetBox/releases). Сейчас бета доступна в исходном коде. Для самостоятельной сборки используйте [инструкцию](docs/BUILD.md).

Встроенное обновление проверяет совместимые релизы этого форка: стабильные сборки остаются на стабильном канале, а официальные RC/бета-сборки проверяют опубликованные бета-релизы. Перед передачей APK системному установщику клиент проверяет контрольную сумму SHA-256, пакет Android, версию и подпись. Установка требует подтверждения пользователя. APK, подписанный другим ключом, нельзя установить поверх существующей версии.

[Как работают обновления через GitHub](https://github.com/quiitar/MonetBox/blob/beta/docs/GITHUB_OTA.md)

## Документация

| Пользователям | Разработчикам |
| --- | --- |
| [Руководство пользователя](docs/USER_GUIDE.ru.md) | [Инструкция по сборке](docs/BUILD.md) |
| [Для продвинутых пользователей](docs/ADVANCED_USER_GUIDE.ru.md) | [Руководство по разработке](docs/DEVELOPMENT_GUIDE.md) |
| [Диагностика сети](docs/DIAGNOSTICS.md) | [Архитектура](docs/ARCHITECTURE.md) |
| [Протоколы](docs/PROTOCOLS.md) | [Модель безопасности](docs/SECURITY.ru.md) |
| [Иконка и айдентика](https://github.com/quiitar/MonetBox/blob/beta/docs/branding/README.md) | [Участие в проекте](CONTRIBUTING.md) |

[Исходный проект](https://github.com/Leadaxe/LxBox) поддерживает оригинальный клиент и подробную инженерную документацию. [Предыдущий подробный README](https://github.com/quiitar/MonetBox/blob/04e56e5128663e58bb2d1d1ceb51c95a303e147a/README.ru.md) сохранён в истории форка. Его скриншоты интерфейса и ссылки на скачивание относятся к оригинальному проекту, а не к текущей бета-версии.

## Проверки бета-версии

Финальный код MonetBox прошёл `flutter analyze` без замечаний, 209 целевых тестов (3 пропущены) и финальную отдельную проверку 71/71. Полный набор Flutter-тестов: 11 671 пройден, 62 пропущены, 1 ранее существовавшая ошибка в отладочном API полей записи, связанная с `payload_id`. Ошибка воспроизводится без наших изменений.

Вёрстка и анимации проверены на ширине 400 dp и 320 dp с масштабом шрифта 1,7×, включая режим уменьшенного движения. Для этой версии ещё не проводилась установка нового APK и замеры производительности на физическом Android-устройстве. [Подробности проверки](https://github.com/quiitar/MonetBox/blob/beta/docs/spec/tasks/827-motion-dock-refinement.md).

## Авторы и лицензия

Проект основан на [Leadaxe/LxBox](https://github.com/Leadaxe/LxBox) и ядре [sing-box-lx](https://github.com/Leadaxe/sing-box-lx). Спасибо авторам и участникам оригинальных проектов.

MonetBox распространяется под лицензией [GNU GPL v3.0](LICENSE). Лицензии сторонних компонентов и сведения об авторах приведены в [LICENSING.md](https://github.com/quiitar/MonetBox/blob/beta/LICENSING.md).

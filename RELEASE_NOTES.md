# MonetBox v2.27.3

**A refreshed Material 3 Expressive interface, a guided first launch, personal color palettes and built-in GitHub updates with an explicit beta opt-in.**

**Обновлённый интерфейс Material 3 Expressive, персональная настройка при первом запуске, цветовые палитры и встроенные обновления с GitHub с отдельным переключателем бета-версий.**

<details open>
<summary><h2>🇬🇧 English</h2></summary>

## What's new

- **MonetBox identity.** New name and adaptive launcher icon, plus a matching monogram in Android notifications.
- **A cleaner everyday interface.** Three primary tabs (Home, Servers and Settings), an animated navigation dock and VPN button, a focused connection screen, and clearer subscription and server controls. Rounded settings islands, tonal colors and less visual clutter make the advanced options easier to explore without sacrificing their functionality.
- **Make it yours on first launch.** Preview the appearance before saving, add a subscription or proxy link, review the detected adapter and see the device-profile option before importing. The setup is optional, and appearance choices remain a draft until confirmed.
- **Personal colors.** Four modes: system, light, dark and AMOLED with a true-black background; six coordinated accent palettes; Android wallpaper colors (Monet) on supported devices. The same palette and preview are available later in Appearance settings. Layouts accommodate large text and respect system reduced-motion preferences.
- **Subscriptions and device profiles.** Streamlined server and subscription presentation, community adapter review (including Forward VPN and Happ), and clearer HWID profile copy feedback and explicit confirmation before import.
- **GitHub OTA updates.** Open **Settings → Updates** to check for releases, download a compatible APK and verify its integrity before Android's installer. A stable GitHub installation defaults to stable releases; an RC defaults to the beta feed. Turn **Receive beta updates** on or off to choose the feed. Changing the option does not start a network check. Play and F-Droid installs keep their own update channels; installation still requires your confirmation.

The VPN core remains the pinned sing-box-lx core (v1.15.0-lx.1-rc.13). Automated widget and updater regression tests cover the changed flows, including narrow layouts, large text and reduced motion. Installation and OTA upgrading of this release on a physical Android device have not been independently verified.

</details>

<details open>
<summary><h2>🇷🇺 Русский</h2></summary>

## Что нового

- **Фирменный стиль MonetBox.** Новое название, адаптивная иконка приложения и соответствующая монограмма в уведомлениях Android.
- **Более удобный интерфейс на каждый день.** Три основные вкладки («Главная», «Серверы» и «Настройки»), анимированный докбар и кнопка VPN, лаконичный экран подключения и понятное управление подписками и серверами. Скруглённые островки настроек, согласованные тональные цвета и меньше визуального шума помогают пользоваться расширенными возможностями без потери функциональности.
- **Настройка под себя при первом запуске.** Можно посмотреть оформление до сохранения, добавить ссылку на подписку или прокси, проверить выбранный адаптер и увидеть настройки профиля устройства перед импортом. Настройку можно пропустить; оформление сохраняется только после подтверждения.
- **Персональные цвета.** Четыре режима: системный, светлый, тёмный и AMOLED с чёрным фоном; шесть согласованных цветовых палитр; цвета обоев Android (Monet) на поддерживаемых устройствах. Те же палитры и предпросмотр доступны позже в настройках оформления. Интерфейс рассчитан на крупный шрифт и учитывает системный режим уменьшенного движения.
- **Подписки и профиль устройства.** Более понятное представление серверов и подписок, проверка адаптеров сообщества (включая Forward VPN и Happ) и понятная обратная связь при копировании профиля HWID и явное подтверждение импорта.
- **OTA-обновления через GitHub.** В разделе **Настройки → Обновления** можно проверить релизы, скачать совместимый APK и проверить его целостность перед системным установщиком Android. Стабильная сборка GitHub по умолчанию получает стабильные релизы, RC — бета-версии. Переключатель **«Получать бета-обновления»** позволяет выбрать канал. Само переключение не запускает сетевую проверку. Сборки Play и F-Droid сохраняют свои каналы обновлений; установка по-прежнему требует вашего подтверждения.

Используется закреплённая версия ядра sing-box-lx (v1.15.0-lx.1-rc.13). Изменённые сценарии покрыты автоматическими widget-тестами и тестами обновлений, в том числе для узких экранов, крупного шрифта и уменьшенного движения. Установка этого релиза и обновление по OTA на физическом Android-устройстве отдельно не подтверждены.

</details>

---

## Installation / Установка

**Important before replacing an older APK:** an in-place update requires the same Android application ID and signing certificate, and a higher Android build number (`versionCode`). Earlier debug APKs from GitHub Actions may have a different signer. If you have already installed a build with a higher `versionCode`, installing v2.27.3 is a downgrade, not an OTA upgrade. Android will not install it over the newer build.

Before any uninstall, export a backup of your settings and subscriptions to a location outside the app. Separately copy your HWID device profile in **Settings → Device profile (HWID)** and save it privately outside the app, since some providers bind subscriptions to this identity. Install the official APK, restore the backup and import the saved device profile if needed before refreshing subscriptions. Review the **Send HWID** setting afterwards.

**Важно перед заменой старой APK:** для обновления поверх существующей установки нужны тот же идентификатор приложения и сертификат подписи, а также больший номер сборки Android (`versionCode`). У отладочных APK из GitHub Actions подпись может отличаться. Если уже установлена сборка с большим `versionCode`, установка v2.27.3 — это понижение версии, а не обновление по OTA. Android не установит её поверх более новой сборки.

Перед удалением приложения экспортируйте резервную копию настроек и подписок в файл вне приложения. Отдельно скопируйте профиль устройства HWID в разделе **Настройки → Профиль устройства (HWID)** и сохраните его в безопасном приватном месте вне приложения: некоторые провайдеры привязывают подписки к этому идентификатору. Установите официальную APK, восстановите копию и при необходимости импортируйте сохранённый профиль до обновления подписок. Затем проверьте настройку отправки HWID.

If you installed the first signed v2.27.3-rc.1, it does not yet have the channel switch. Download the stable APK manually and install it over the RC if the signatures match. In RC builds that offer the switch, turn off Receive beta updates and check for updates to move back to stable.

Если у вас первая подписанная v2.27.3-rc.1, переключателя канала в ней ещё нет. Скачайте стабильную APK вручную и установите поверх RC при совпадающей подписи. В RC-сборках с переключателем выключите «Получать бета-обновления» и проверьте обновления для перехода на стабильный канал.

Choose the APK for your device from the release assets (the `LxBox` filenames are retained for updater compatibility). For a compatible, same-signer ARM64 installation, for example:

Выберите APK для архитектуры своего устройства из файлов релиза (имена `LxBox` сохранены для совместимости с обновлятором). Пример для совместимой установки ARM64 с той же подписью:

```bash
adb install -r LxBox-v2.27.3-arm64-v8a.apk
```

[Previous upstream release notes / Предыдущий журнал из исходного проекта: L×Box v2.27.2](https://github.com/quiitar/MonetBox/blob/v2.27.3/docs/releases/v2.27.2.md).

# MonetBox v2.27.6-rc.1

**A beta with quick latency checks in the VPN notification.**

**Бета-версия с быстрой проверкой задержки в уведомлении VPN.**

**新增 VPN 通知栏延迟检测的测试版。**

<details open>
<summary>English</summary>

- **Notification ping.** Tap Ping in the active VPN notification to perform a one-shot latency test of the selected default-route proxy. Checking, the last measured delay in milliseconds, or failure appears in the notification without opening the app.
- Stop and Restart retain their existing actions. When the enabled Taildrop Send action already occupies the third slot, it takes priority over Ping. Repeated taps do not overlap tests, and stale results from a stopped session or a changed route are discarded.
- All fixes from v2.27.5 are retained; the signing, update channels, and pinned core are unchanged.

</details>

<details open>
<summary>Русский</summary>

- **Пинг в уведомлении.** Нажмите «Пинг» в активном уведомлении VPN, чтобы один раз измерить задержку выбранного прокси маршрута по умолчанию. Проверка, последний результат в миллисекундах или ошибка отображаются прямо в уведомлении, не открывая приложение.
- Кнопки «Остановить» и «Рестарт» сохранены. Если третий слот уже занят включённой кнопкой отправки Taildrop, приоритет остаётся за ней. Повторные нажатия не запускают параллельные проверки, а устаревшие результаты после остановки сеанса или смены маршрута отбрасываются.
- Сохранены все исправления v2.27.5, подпись, каналы обновлений и закреплённая версия ядра не изменены.

</details>

<details open>
<summary>简体中文</summary>

- **通知栏延迟检测。** 点击正在运行的 VPN 通知中的「延迟」，即可对默认路由当前选中的代理执行一次延迟测试。无需打开应用，通知即可显示检测中、上次测得的毫秒延迟或失败。
- 保留「停止」与「重启」操作。如果已启用的 Taildrop 发送操作占用第三个位置，则优先保留该操作。连续点击不会并行执行检测；会话停止或路由变更后丢弃过时结果。
- 保留 v2.27.5 的全部修复，签名、更新渠道与固定核心版本不变。

</details>

## Installation · Установка · 安装

**English.** This is a prerelease, not a stable update. To test it on a compatible signed GitHub installation, open **Settings → Updates**, enable **Receive beta updates**, and tap **Check now**. Download the compatible APK, then confirm installation in Android. An in-place update requires the same application ID and signing certificate plus a higher Android build number.

**Русский.** Это предварительная сборка, не обновление стабильного канала. Чтобы проверить её на совместимой подписанной GitHub-установке, откройте **Настройки → Обновления**, включите **«Получать бета-обновления»** и нажмите **«Проверить сейчас»**. Скачайте совместимый APK и подтвердите установку в Android. Для обновления поверх приложения нужны тот же идентификатор, та же подпись и больший номер сборки Android.

**简体中文。** 这是预发布测试版，不是稳定渠道更新。若要在兼容的 GitHub 签名版上测试，请打开 **设置 → 更新**，启用 **接收测试版更新**，然后选择 **立即检查**。下载兼容的 APK 并在 Android 中确认安装。覆盖更新要求应用标识、签名证书一致，且 Android 构建号更高。

[Previous stable · Предыдущая стабильная версия · 上一稳定版本: v2.27.5](https://github.com/quiitar/MonetBox/releases/tag/v2.27.5)

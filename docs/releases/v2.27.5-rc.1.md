# MonetBox v2.27.5-rc.1

**A beta focused on VPN reliability and device identity.**

**Бета-версия с улучшениями надёжности VPN и профиля устройства.**

**专注 VPN 可靠性和设备身份的测试版。**

<details open>
<summary>English</summary>

- VPN permission. The system consent dialog can stay open without an artificial timeout; duplicate start requests are prevented and a refusal is reflected immediately instead of leaving the app stuck in a connecting state.
- Routing. Duplicate direction tags are repaired when loading settings or restoring a backup; the configured direction and its custom name take priority.
- Device profile (HWID). Backup and workspace restoration now refresh the active subscription identity before the next request. Merge preserves the existing device profile and opt-out; a fresh installation can restore a matching valid donor profile.
- Android 8. Prevent R8 from merging native connection-owner callbacks, addressing an upstream per-app routing issue. The compiled APK is checked for this regression; real Android 8 device testing is still pending.
- VPN core. Updated the pinned sing-box-lx core from rc.13 to rc.15 with the current API and all supported architectures retained. WireGuard chain waiting is bounded in the core; existing chain limits and settings remain unchanged.
</details>

<details open>
<summary>Русский</summary>

- Разрешение VPN. Системный диалог теперь может оставаться открытым без искусственного таймаута; повторные запросы запуска блокируются, отказ сразу отражается в статусе вместо зависания на подключении.
- Маршрутизация. При загрузке настроек и восстановлении резервной копии исправляются дубли тегов направлений с приоритетом настроенного направления и его пользовательского имени.
- Профиль устройства (HWID). После восстановления бэкапа или рабочего пространства активный профиль подписок перечитывается до следующего запроса. При объединении сохраняются существующий профиль и отказ от передачи HWID; чистая установка может восстановить корректный профиль из бэкапа.
- Android 8. Запрещено объединение R8 нативных колбэков определения владельца соединения, чтобы устранить известную проблему маршрутизации по приложениям из L×Box. Собранный APK проверяется на эту регрессию; проверка на реальном Android 8 ещё предстоит.
- VPN-ядро. Закреплённое ядро sing-box-lx обновлено с rc.13 до rc.15 с сохранением API и всех поддерживаемых архитектур. В ядре ограничено время ожидания цепочек WireGuard; существующие лимиты и настройки сохранены.
</details>

<details open>
<summary>简体中文</summary>

- VPN 授权。系统授权对话框不再受人为超时限制，避免重复启动请求；拒绝授权后立即更新状态，不再卡在连接中。
- 路由。加载配置或恢复备份时修复重复的方向标签，优先保留已配置的方向及其自定义名称。
- 设备配置（HWID）。恢复备份或工作区后，在下一次订阅请求之前重新加载当前身份。合并时保留已有设备配置和 HWID 禁用状态；全新安装可恢复有效且一致的备份配置。
- Android 8。禁止 R8 合并用于识别连接所属应用的原生回调，以解决 L×Box 上游的应用分流问题。已对编译后的 APK 执行回归检查，仍需在真实 Android 8 设备上验证。
- VPN 核心。固定使用的 sing-box-lx 核心从 rc.13 更新至 rc.15，保留现有 API 和全部受支持架构。核心限制了 WireGuard 链路等待时间，原有链路限制和设置保持不变。
</details>

## Installation · Установка · 安装

**English.** To update a GitHub installation, open **Settings → Updates**, enable **Receive beta updates**, then tap **Check now**. Tap **Download APK**, wait for verification, then tap **Install update** and confirm in Android. If Android asks, allow installs from MonetBox in system settings before retrying the installation. You can also download the APK matching your device architecture directly from this release. An in-place update requires the same application ID, the same signing certificate, and a greater Android build number. If your installed APK uses a different signer, save a backup of settings and subscriptions and privately save any required HWID profile outside the app before replacing it. The LxBox filename prefix remains for updater compatibility.

**Русский.** Чтобы обновить GitHub-сборку, откройте **Настройки → Обновления**, включите **«Получать бета-обновления»**, затем нажмите **«Проверить сейчас»**. Нажмите **«Скачать APK»**, дождитесь проверки, нажмите **«Установить»** и подтвердите установку в Android. Если система попросит разрешить установку из MonetBox, сделайте это в настройках Android и повторите установку. APK для архитектуры вашего устройства также можно скачать из файлов этого релиза. Для обновления поверх приложения нужны тот же идентификатор, та же подпись и больший номер сборки Android. Если APK подписан другим ключом, перед заменой сохраните резервную копию настроек и подписок, а нужный профиль HWID сохраните отдельно в безопасном месте вне приложения. Префикс LxBox в имени APK сохранён для совместимости обновлятора.

**简体中文。** 如需更新 GitHub 安装版，请打开 **设置 → 更新**，启用 **接收测试版更新**，然后选择 **立即检查**。选择 **下载 APK**，等待验证，再选择 **安装更新** 并在 Android 中确认安装。若系统提示，请在 Android 设置中允许 MonetBox 安装应用后重试。也可在此发布的附件中下载设备架构适配的 APK。覆盖更新要求应用标识和签名证书一致，且 Android 构建号更高。如果现有 APK 使用不同签名，请先将设置、订阅及所需的 HWID 配置私下备份到应用之外。为保持更新器兼容性，文件名保留 LxBox 前缀。

[Previous beta · Предыдущая бета-версия · 上一测试版: v2.27.4-rc.2](https://github.com/quiitar/MonetBox/releases/tag/v2.27.4-rc.2)

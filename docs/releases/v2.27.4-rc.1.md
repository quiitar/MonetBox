# MonetBox v2.27.4-rc.1

**Beta preview of the new Theme Studio, personalized touch feedback and refined Material 3 Expressive interface.**

**Бета-версия новой студии тем, персонального отклика и обновлённого интерфейса Material 3 Expressive.**

**新版主题工作室、个性化触摸反馈及优化后的 Material 3 Expressive 界面的测试版。**

<details open>
<summary>English</summary>

- **Theme Studio.** Create light, dark and AMOLED appearance profiles; edit colors, wallpaper, shapes, spacing, supported labels, navigation and animations. Preview changes, save a revision, then apply it separately to your workspace. Restore the standard appearance at any time.
- **Personal feedback.** Choose sound and vibration independently for supported actions, use presets, short built-in cues or a local PCM WAV, and preview explicitly. Some controls use category feedback; preview-only entries do not control live events. Applying a theme does not grant feedback permission: approve it locally, with system sound, vibration and Do Not Disturb settings taking priority.
- **Connection and navigation.** Refined Orbit connection motion, a more focused server chooser, compact layouts, clearer subscription actions, accessible text and reduced-motion behavior.
- **Portable themes and privacy.** Import and export validated `.monettheme` profiles; read the compatible community catalog only when requested. A theme cannot add executable code, subscription credentials or network settings, and local feedback approval does not travel with it.
- **Quality and reliability.** The scoped regression checks cover profile persistence, local feedback revocation, navigation and compact interfaces. The VPN core remains pinned.

These are the planned notes for a release candidate, not a stable release. Physical Android installation, actual sound/vibration behavior and OTA upgrading still require device verification.

[Theme Studio guide](https://github.com/quiitar/MonetBox/blob/beta/docs/THEME_STUDIO.md) · [Community Themes](https://github.com/quiitar/community-themes)

</details>

<details open>
<summary>Русский</summary>

- **Студия тем.** Создавайте светлые, тёмные и AMOLED-профили оформления, настраивайте цвета, обои, формы, отступы, поддерживаемые подписи, навигацию и анимации. Сначала посмотрите результат, сохраните редакцию, затем отдельно примените её к рабочему пространству. В любой момент можно вернуть стандартный вид.
- **Персональный отклик.** Независимо настраивайте звук и вибрацию для поддерживаемых действий, выбирайте пресеты, короткие встроенные звуки или локальный PCM WAV и явно проверяйте результат. Часть элементов наследует отклик категории; пункты только для предпросмотра не управляют реальными событиями. Применение темы не включает её эффекты автоматически: нужно отдельное локальное согласие, приоритет сохраняется за системным звуком, вибрацией и режимом «Не беспокоить».
- **Подключение и навигация.** Доработанная анимация Orbit, более удобный выбор серверов, компактные экраны, понятные действия с подписками, поддержка крупного текста и уменьшенного движения.
- **Переносимые темы и приватность.** Импортируйте и экспортируйте проверенные профили `.monettheme`; каталог сообщества открывается по явному запросу. Тема не может добавлять исполняемый код, учётные данные подписок или сетевые настройки, а согласие на отклик не переносится вместе с файлом.
- **Качество и надёжность.** Целевые регрессионные проверки охватывают сохранение профилей, отзыв локального согласия, навигацию и компактный интерфейс. Версия VPN-ядра остаётся закреплённой.

Это описание планируемого релиз-кандидата, а не стабильного релиза. Установку на реальном Android-устройстве, фактическую работу звука и вибрации и обновление по OTA ещё нужно проверить на устройстве.

[Руководство по студии тем](https://github.com/quiitar/MonetBox/blob/beta/docs/THEME_STUDIO.ru.md) · [Community Themes](https://github.com/quiitar/community-themes)

</details>

<details open>
<summary>简体中文</summary>

- **主题工作室。** 创建浅色、深色和纯黑 AMOLED 外观配置，编辑配色、壁纸、形状、间距、支持的标签、导航及动效。先预览、保存版本，再单独将其应用到工作空间。随时可以恢复默认外观。
- **个性化反馈。** 为受支持的操作独立配置声音与振动，选择预设、内置短音效或本地 PCM WAV，并主动试听。部分控件继承类别反馈；仅预览项目不控制实际事件。应用主题不会自动授权其反馈，需要在本机单独批准；系统声音、振动和勿扰设置始终优先。
- **连接与导航。** 优化 Orbit 连接动效，改进服务器选择、紧凑布局和订阅操作，支持大字体及减少动态效果设置。
- **可移植主题与隐私。** 导入和导出经过验证的 `.monettheme` 配置，仅在主动请求时浏览兼容的社区目录。主题无法添加可执行代码、订阅凭据或网络设置，本地反馈授权也不会随文件转移。
- **质量与可靠性。** 定向回归测试覆盖配置保存、本地反馈授权撤销、导航和紧凑界面。VPN 核心版本保持固定。

这是计划中的候选发布版说明，并非稳定版。仍需在真实 Android 设备上验证安装、实际声音及振动效果和 OTA 升级。

[主题工作室指南](https://github.com/quiitar/MonetBox/blob/beta/docs/THEME_STUDIO.zh-CN.md) · [Community Themes](https://github.com/quiitar/community-themes)

</details>

## Installation · Установка · 安装

An in-place Android update requires the same application ID and signing certificate, and a compatible build number. If your installed APK uses a different signer, export settings and subscriptions and privately save any required HWID profile outside the app before replacing it. Android installation always requires confirmation. Select the APK matching your device architecture (`arm64-v8a`, `armeabi-v7a`, `x86_64` or `universal`). The `LxBox` asset filename prefix remains for updater compatibility.

Для обновления поверх текущей установки нужны совпадающие идентификатор приложения и сертификат подписи, а также совместимый номер сборки. Если текущая APK подписана другим ключом, перед заменой сохраните настройки, подписки и при необходимости профиль HWID в приватном месте вне приложения. Установка всегда требует подтверждения. Выберите APK под архитектуру (`arm64-v8a`, `armeabi-v7a`, `x86_64` или `universal`). Префикс `LxBox` в имени файла сохранён для совместимости обновлятора.

在现有安装上更新需要相同的应用标识及签名证书，并具备兼容的构建编号。如果当前 APK 使用不同签名，请先将设置、订阅及所需的 HWID 配置私下备份到应用之外。安装始终需要确认。请选择设备架构适配的 APK（`arm64-v8a`、`armeabi-v7a`、`x86_64` 或 `universal`）。为保持更新器兼容性，文件名保留 `LxBox` 前缀。

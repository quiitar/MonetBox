# MonetBox v2.27.5

**A reliability, privacy and interface update.**

**Обновление надёжности, конфиденциальности и интерфейса.**

**可靠性、隐私与界面更新。**

<details open>
<summary>English</summary>

- **Privacy.** Statistics settings now use transactional updates; withdrawn consent cannot be restored by delayed background preparation. Subscription errors hide sensitive link data.
- **VPN lifecycle.** Improved permission handling, state reconciliation, start/stop sequencing and background recovery; retained the pinned sing-box-lx rc.15 core and supported architectures. Android 7 compatibility and Android 8 callback preservation were addressed; real-device checks remain separate.
- **Backups and workspaces.** Serialized settings writes, safer recovery after an interrupted workspace switch, and validation before restoring configuration. Routing dependencies and restore summaries are checked more carefully.
- **Subscriptions and device profiles.** Cached server lists are isolated by request identity, delayed refreshes cannot replace a newly edited source, invalid expiry dates are handled, and opting out of HWID is respected by adapter templates.
- **Home and navigation.** Connection actions respect the current session, obsolete gestures and hints are cancelled across tabs, and Signal adapts its connection label to large text. The Station dock, original icons and both home designs are retained.
- **Adaptive interface and accessibility.** Improved compact and large-text layouts for QR transfer, traffic statistics, speed tests, dialogs and server filters. App-picker focus and checkbox labels are clearer; reduced motion is respected.
- **Settings and localization.** Corrected language switching, permission dialogs, diagnostic statuses, warnings and translations. About now focuses on GitHub installation, with obsolete donation entries removed.

</details>

<details open>
<summary>Русский</summary>

- **Конфиденциальность.** Настройки статистики обновляются согласованно: отозванное согласие не восстанавливается отложенной подготовкой отчёта. В ошибках подписок скрываются чувствительные данные ссылок.
- **Работа VPN.** Улучшены обработка разрешений, синхронизация состояния, последовательность запуска и остановки, восстановление в фоне. Сохранены ядро sing-box-lx rc.15 и поддерживаемые архитектуры. Учтена совместимость Android 7 и сохранение колбэков Android 8; проверки на физических устройствах остаются отдельным этапом.
- **Бэкапы и рабочие пространства.** Сохранение настроек выполняется последовательно, восстановление после прерванной смены рабочего пространства стало безопаснее, конфигурация проверяется перед восстановлением. Уточнены зависимости маршрутизации и итог импорта.
- **Подписки и профиль устройства.** Кэш списков серверов разделён по профилям запросов, устаревшие обновления не заменяют изменённый источник, некорректные даты обрабатываются, а шаблоны адаптеров учитывают отказ от передачи HWID.
- **Главная и навигация.** Действия подключения учитывают текущий сеанс, устаревшие жесты и подсказки отменяются при смене вкладки, а «Сигнал» адаптирует надпись кнопки к крупному шрифту. Докбар «Станция», исходные иконки и оба дизайна главной сохранены.
- **Адаптивность и доступность.** Доработаны компактные экраны и крупный шрифт при переносе QR, просмотре статистики, тесте скорости, диалогах и фильтрах серверов. Улучшены фокус и подписи чекбоксов выбора приложений; учитывается уменьшение движения.
- **Настройки и локализация.** Исправлены смена языка, диалоги разрешений, статусы диагностики, предупреждения и переводы. Раздел «О приложении» ориентирован на установку с GitHub; устаревшие пункты поддержки удалены.

</details>

<details open>
<summary>简体中文</summary>

- **隐私。** 使用统计设置以事务方式更新，已撤回的同意不会被延迟的后台报告恢复。订阅错误隐藏链接中的敏感数据。
- **VPN 生命周期。** 改进权限处理、状态同步、启动与停止顺序以及后台恢复；保留 sing-box-lx rc.15 核心及受支持架构。处理 Android 7 兼容性与 Android 8 回调保留问题，真机验证仍需另行进行。
- **备份与工作区。** 设置按顺序保存，工作区切换中断后的恢复更安全，恢复配置前进行验证。更仔细地检查路由依赖及导入结果。
- **订阅与设备配置。** 按请求身份隔离服务器缓存，延迟刷新不会覆盖已修改的来源，处理无效到期日期，并使适配器模板遵循禁用 HWID 的选择。
- **主页与导航。** 连接操作与当前会话一致，切换页面时取消过时的手势和提示，「信号」布局适配大字体。保留站点式导航栏、原版图标及两种主页设计。
- **自适应界面与无障碍。** 优化二维码传输、流量统计、测速、对话框及服务器筛选的小屏和大字体布局。改进应用选择器焦点及复选框标签，尊重减少动态效果设置。
- **设置与本地化。** 修正语言切换、权限对话框、诊断状态、警告及翻译。「关于」页面专注 GitHub 安装，移除过时的捐助入口。

</details>

## Installation · Установка · 安装

**English.** Updating a signed GitHub installation from v2.27.4: open **Settings → Updates**, leave **Receive beta updates** off to use the stable channel, and tap **Check now**. Download the compatible APK, then confirm installation in Android. If Android asks, allow installation from MonetBox in system settings before retrying. You can also download the APK for your device from this release. An in-place update requires the same application ID and signing certificate and a higher Android build number. If your APK uses a different signer, back up your settings and subscriptions and privately save any HWID profile you need before replacing it.

**Русский.** Чтобы обновить подписанную GitHub-сборку с v2.27.4, откройте **Настройки → Обновления**, оставьте **«Получать бета-обновления»** выключенным и нажмите **«Проверить сейчас»**. Скачайте совместимый APK и подтвердите установку в Android. Если система попросит разрешить установку из MonetBox, сделайте это в настройках Android и повторите установку. APK для своего устройства также можно скачать из файлов этого релиза. Для обновления поверх приложения нужны тот же идентификатор, та же подпись и больший номер сборки Android. Если подпись отличается, перед заменой сохраните резервную копию настроек и подписок, а нужный профиль HWID сохраните отдельно в безопасном месте.

**简体中文。** 如需从 v2.27.4 的 GitHub 签名版更新，请打开 **设置 → 更新**，关闭 **接收测试版更新**以使用稳定渠道，然后选择 **立即检查**。下载兼容的 APK 并在 Android 中确认安装。若系统提示，请在 Android 设置中允许 MonetBox 安装应用后重试。也可在此发布的附件中下载适合设备的 APK。覆盖更新要求应用标识和签名证书一致，且 Android 构建号更高。如果现有 APK 的签名不同，请先备份设置和订阅，并在私密位置另存所需的 HWID 设备配置。

[Previous release · Предыдущий релиз · 上一版本: v2.27.4](https://github.com/quiitar/MonetBox/releases/tag/v2.27.4)

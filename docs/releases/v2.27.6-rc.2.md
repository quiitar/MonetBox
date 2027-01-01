# MonetBox v2.27.6-rc.2

**A beta with six new interface styles, configurable widgets and clearer privacy controls.**

**Бета с шестью новыми дизайнами интерфейса, настраиваемыми виджетами и улучшенной приватностью.**

**新增六种界面设计、可自定义小组件及隐私改进的测试版。**

<details open>
<summary>English</summary>

- Six optional interface designs are available in Appearance: Poster, Section, Axis, Mosaic, Prism and Obsidian. They change the home composition, dock and list presentation across Home, Servers, Routes and Settings. Default and Signal remain available; connection actions and original icons are preserved.
- Signal now has a livelier nine-second breathing cycle. Its original layout and contours remain recognizable; background and reduced-motion behavior are preserved.
- Customizable Control and Station launcher widgets offer Standard, Mosaic and Console layouts with per-widget colors, theme and shape. Widgets and the quick settings tile reflect the actual VPN state without periodic polling.
- The active VPN notification displays the clean MonetBox title and plain-text Restart. Ping can be configured individually, retaining the existing priority of Stop, Restart and available Send when Android’s three action slots are occupied.
- Eligible HTTPS subscription refreshes use conditional requests to avoid downloading unchanged lists again. Working data is retained; batch refresh reports changed and failed subscriptions separately.
- Subscription links are hidden until explicitly revealed and can be copied without revealing them. JSON backup export warns about unencrypted private data.
- Diagnostics includes a separate support summary with preview and copy of allowlisted application facts. It excludes server addresses, names, credentials and logs; the existing advanced diagnostic export is retained.
- This is an opt-in beta. The stable channel, application identity, signing configuration and pinned VPN core are unchanged. Physical device verification is separate.

</details>

<details open>
<summary>Русский</summary>

- В разделе «Внешний вид» появились шесть дополнительных дизайнов интерфейса: «Плакат», «Секция», «Ось», «Мозаика», «Призма» и «Обсидиан». Они меняют композицию главной, докбар и оформление списков на вкладках «Главная», «Серверы», «Маршруты» и «Настройки». Стандартный дизайн и «Сигнал» сохранены, логика подключения и оригинальные иконки не менялись.
- У «Сигнала» более живая девятисекундная анимация изменения формы. Сохранены исходная композиция, характер геометрии, остановка фоновой анимации и поддержка уменьшенного движения.
- Настраиваемые виджеты «Переключатель» и «Станция» поддерживают стандартное оформление, «Мозаику» и «Пульт», индивидуальный цвет, тему и форму. Виджеты и плитка быстрых настроек отражают реальное состояние VPN без периодического опроса.
- В активном уведомлении VPN теперь чистый заголовок MonetBox и «Рестарт» без эмодзи. «Пинг» можно настроить отдельно; при занятых трёх слотах Android кнопки остановки, рестарта и доступной отправки сохраняют приоритет.
- Для подходящих HTTPS-подписок используются условные запросы, чтобы не загружать неизменившиеся списки повторно. Рабочие данные сохраняются, а при групповом обновлении отдельно показано число изменённых и неудачных обновлений.
- Ссылки подписок скрыты до явного показа; скопировать их можно без раскрытия. Экспорт JSON предупреждает о незашифрованных конфиденциальных данных.
- В «Диагностике» появилась отдельная сводка для поддержки с предпросмотром и копированием безопасных сведений о приложении. Адреса и имена серверов, ключи и журналы в неё не входят; прежний расширенный экспорт диагностики остаётся доступен.
- Это бета-версия, доступная при включении канала предварительных обновлений. Стабильный канал, идентификатор приложения, конфигурация подписи и закреплённое VPN-ядро не изменены. Проверка на физическом устройстве проводится отдельно.

</details>

<details open>
<summary>简体中文</summary>

- 在外观设置中新增六种可选界面设计：海报、分区、轴线、马赛克、棱镜和黑曜石。它们调整主页布局、底部导航及服务器、路由、设置列表的表现。保留默认与信号设计、原始图标及连接逻辑。
- 信号设计的呼吸变形周期缩短至九秒，更具动感；保留原始布局与轮廓风格，并遵循后台暂停和减少动态效果设置。
- 桌面控制与站点小组件可独立设置颜色、主题和形状，并提供标准、马赛克和控制台布局。小组件和快捷设置磁贴反映实际 VPN 状态，无需定期轮询。
- 运行中的 VPN 通知使用简洁的 MonetBox 标题和无表情符号的重启文字。可单独设置延迟检查；Android 的三个操作位置占满时，仍优先保留停止、重启和可用的发送操作。
- 符合条件的 HTTPS 订阅使用条件请求，避免重复下载未变化的列表。保留已有可用数据，并在批量刷新时分别显示已更新和失败的订阅数量。
- 订阅链接默认隐藏，可主动显示，也可以在不显示的情况下复制。导出 JSON 备份时会提示未加密的隐私数据。
- 诊断页面新增独立的支持摘要，可预览并复制允许公开的应用信息，不包含服务器地址、名称、凭据或日志，保留原有高级诊断导出。
- 此版本为自愿启用的测试版。稳定渠道、应用标识、签名配置和固定 VPN 核心保持不变，真机验证另行进行。

</details>

## Installation · Установка · 安装

**English.** This is a prerelease, not a stable update. To test it on a compatible signed GitHub installation, open **Settings → Updates**, enable **Receive beta updates**, and tap **Check now**. Download the compatible APK, then confirm installation in Android. An in-place update requires the same application ID and signing certificate plus a higher Android build number.

**Русский.** Это предварительная сборка, не обновление стабильного канала. Чтобы проверить её на совместимой подписанной GitHub-установке, откройте **Настройки → Обновления**, включите **«Получать бета-обновления»** и нажмите **«Проверить сейчас»**. Скачайте совместимый APK и подтвердите установку в Android. Для обновления поверх приложения нужны тот же идентификатор, та же подпись и больший номер сборки Android.

**简体中文。** 这是预发布测试版，不是稳定渠道更新。若要在兼容的 GitHub 签名版上测试，请打开 **设置 → 更新**，启用 **接收测试版更新**，然后选择 **立即检查**。下载兼容的 APK 并在 Android 中确认安装。覆盖更新要求应用标识、签名证书一致，且 Android 构建号更高。

[Previous stable · Предыдущая стабильная версия · 上一稳定版本: v2.27.5](https://github.com/quiitar/MonetBox/releases/tag/v2.27.5)

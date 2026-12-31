# MonetBox v2.27.6-rc.3

**Three complete interface designs, with accessibility, reliability and privacy improvements.**

**Три полноценных дизайна интерфейса и улучшения доступности, стабильности и приватности.**

**三种完整界面设计，并改进易用性、可靠性与隐私体验。**

<details open>
<summary>English</summary>

- Atlas introduces editorial typography, flat lists, a clear connection action and an animated navigation rule. The Home, Servers, Routes and Settings tabs have their own distinct layout.
- Control panel uses an instrument-style dashboard with the actual connection state, a data panel, structured server and route lists, and adaptive controls. Form uses expressive asymmetric modules, a full-width connection action, separate traffic tiles and a distinctive navigation shape. Both redesign all four tabs.
- Appearance now offers Default, Signal and the three complete new designs instead of the six earlier alternatives. Existing saved design choices map to their successors. Original icons, connection actions, dynamic colors, light, dark and AMOLED modes are retained; reduced motion and large text are respected. Default and Signal retain their existing layouts.
- Settings search and its results are easier to use with the keyboard open in landscape. Repeated input, focus, clearing and the usual portrait layout were checked. Settings search recognizes the three new design names, former names as aliases, backups and the diagnostic summary in English, Russian and Chinese.
- Compact headings and lists in DNS settings, node notices and the find-and-replace preview were rearranged to reduce clipped text. Details and Copy actions have at least 48 dp touch targets. An empty folder scrolls when the instructions do not fit; its usual centered layout remains unchanged.
- In standard widgets the connection text and icon share one touch target. A separate visible button opens configuration, and narrow widgets use full compact controls rather than clipping text.
- Delayed display results after reconnecting, changing the selected node or returning from the background no longer overwrite the current state.
- Unnecessary periodic UI timers stop in the background or when no data needs refreshing; actual recording and history are retained.
- Jumping to an item in long lists respects actual row heights; highlights do not move to a different item, and scrolling already started by the user takes priority. Renaming a folder after reordering the list uses the selected entry's current identity. The action is canceled if that entry disappears or is replaced.
- Repeated reconstruction of the folder badge map has been eliminated. In a synthetic test with 160 entries, list reads decreased by about 37–45 times; phone performance was not measured. When switching workspaces, the column count is reloaded from the current settings; returning from another workspace no longer carries over the wrong layout preference.
- URL copying is confirmed only after a successful clipboard response. Errors and stale states are handled; local-file technical identifiers and unsuitable formats are no longer presented as copyable URLs.
- Backup and rules-file export distinguish cancellation, unconfirmed results and handoff to the selected application; cancellation no longer falsely reports a successful export. Before transferring a backup to a computer, the app warns that unencrypted JSON may contain private data.

</details>

<details open>
<summary>Русский</summary>

- «Атлас»: крупная редакционная типографика, плоские списки, заметное управление подключением и подвижная линия докбара. Собственная компоновка всех четырёх вкладок: «Главная», «Серверы», «Маршруты» и «Настройки».
- «Пульт»: приборная панель с реальным состоянием подключения, структурированными списками серверов и маршрутов, адаптивными блоками управления. «Форма»: асимметричные модули, широкая кнопка подключения, отдельные плитки трафика и выразительная геометрия докбара. Оба дизайна меняют все четыре вкладки.
- Во «Внешнем виде» теперь пять вариантов: стандартный, «Сигнал», «Атлас», «Пульт» и «Форма» вместо шести прежних дополнительных стилей. Сохранённые варианты сопоставляются с новыми. Оригинальные иконки, управление подключением, динамические цвета, светлая, тёмная и AMOLED-темы сохранены; учитываются крупный шрифт и уменьшение движения. Стандартный дизайн и «Сигнал» сохранили прежнюю компоновку.
- Поле поиска настроек и результаты стали доступнее при открытой клавиатуре в альбомной ориентации; проверен повторный ввод, фокус, очистка и обычный портретный вид. Поиск настроек находит названия трёх новых дизайнов, прежние названия как синонимы, резервное копирование и диагностическую сводку на русском, английском и китайском.
- Перестроены компактные заголовки и списки в настройках DNS, уведомлениях узла и предпросмотре поиска/замены: меньше обрезанного текста, кнопки «Детали» и «Копировать» получили область нажатия не менее 48 dp. Пустая папка прокручивается, если инструкции не помещаются; обычное центрированное состояние сохраняется.
- В стандартных виджетах текст и значок подключения относятся к одной области нажатия; отдельная видимая кнопка открывает настройки, а узкий виджет переходит к полноценным компактным элементам вместо обрезки текста.
- Исправлено отображение запоздалых результатов после переподключения, смены узла и возврата из фона: старые ответы не должны перезаписывать актуальное состояние.
- Лишние периодические таймеры интерфейса остановлены в фоне и когда нет данных, требующих обновления; фактическая запись и история сохраняются.
- Переход к выбранному элементу больших списков учитывает фактическую высоту строк; подсветка не переносится на другой элемент, а уже начатая пользователем прокрутка имеет приоритет. При переименовании папки после перестановки списка используется текущая идентичность выбранной записи; если запись исчезла или подменена, действие отменяется.
- Устранено повторное построение карты для отображения значков в папках. В синтетическом тесте на 160 записей количество чтений списка уменьшилось примерно в 37–45 раз; производительность телефона отдельно не измерялась. При переключении рабочего пространства количество колонок перечитывается из текущих настроек; при возврате из другого пространства прежняя настройка не переносится ошибочно.
- Копирование URL подтверждается только после успешного ответа буфера обмена; показ ошибки и устаревшие состояния обработаны. Технические идентификаторы локальных файлов и строки неподходящих форматов больше не показываются как URL для копирования.
- Экспорт резервной копии и файла правил различает отмену, неподтверждённый результат и передачу выбранному приложению; больше нет ложного сообщения об успешном экспорте после отмены. Перед переносом резервной копии на компьютер показывается предупреждение о незашифрованном JSON, который может содержать приватные данные.

</details>

<details open>
<summary>简体中文</summary>

- 图册：采用编辑式大字排版、平面列表、清晰的连接操作和动态底部导航指示线。主页、服务器、路由和设置均采用独立布局。
- 控制台：仪表式界面展示实际连接状态、结构化的服务器和路由列表及自适应控制模块。造型：采用不对称模块、全宽连接按钮、独立流量卡片和独特的底部导航形状。两种设计均覆盖四个主要页面。
- 外观提供默认、信号、图册、控制台和造型五种选项，替代先前六种附加样式。已保存的旧样式会映射到对应的新样式。保留原始图标、连接操作、动态颜色、浅色、深色和 AMOLED 模式，并尊重大字体及减少动态效果设置。默认和信号布局保持不变。
- 横屏打开键盘时，设置搜索框及结果更易操作；已检查重复输入、焦点、清除及常规竖屏布局。 设置搜索支持三种新设计的名称及旧名称别名，并可使用英语、俄语和简体中文查找备份与诊断摘要。
- 重新布局 DNS 设置、节点通知和查找替换预览中的紧凑标题及列表，减少文字截断；详情和复制操作的点击区域至少为 48 dp。 空文件夹中的说明超出可用空间时支持滚动，正常居中布局保持不变。
- 标准小组件的连接文字和图标共用点击区域，独立可见的按钮打开配置；狭窄小组件使用完整的紧凑控件而非截断文字。
- 修复重新连接、切换节点及从后台返回后过时结果覆盖当前显示状态的问题。
- 应用进入后台或没有需要更新的数据时停止不必要的界面定时器；保留实际记录及历史。
- 长列表跳转考虑实际行高，高亮不会转移到其他条目，优先保留用户已经开始的滚动。 列表重新排序后重命名文件夹时使用选中条目的当前身份；条目消失或被替换时取消操作。
- 消除文件夹徽标映射的重复构建。在包含 160 条记录的合成测试中，列表读取次数减少约 37 至 45 倍；未测量真机性能。 切换工作区时重新读取当前的列数设置，从其他工作区返回时不再错误沿用布局偏好。
- 仅在剪贴板返回成功后确认 URL 已复制；处理错误和过时状态。技术性本地文件标识和不适当格式不再作为可复制 URL 显示。
- 备份与规则文件导出区分取消、未确认结果及交给所选应用；取消后不再错误报告导出成功。 将备份传输到电脑前，应用会提醒未加密的 JSON 可能包含私人数据。

</details>

## Installation · Установка · 安装

**English.** This is a prerelease, not a stable update. To test it on a compatible signed GitHub installation, open **Settings → Updates**, enable **Receive beta updates**, and tap **Check now**. Download the compatible APK, then confirm installation in Android. An in-place update requires the same application ID and signing certificate plus a higher Android build number.

**Русский.** Это предварительная сборка, не обновление стабильного канала. Чтобы проверить её на совместимой подписанной GitHub-установке, откройте **Настройки → Обновления**, включите **«Получать бета-обновления»** и нажмите **«Проверить сейчас»**. Скачайте совместимый APK и подтвердите установку в Android. Для обновления поверх приложения нужны тот же идентификатор, та же подпись и больший номер сборки Android.

**简体中文。** 这是预发布测试版，不是稳定渠道更新。若要在兼容的 GitHub 签名版上测试，请打开 **设置 → 更新**，启用 **接收测试版更新**，然后选择 **立即检查**。下载兼容的 APK 并在 Android 中确认安装。覆盖更新要求应用标识、签名证书一致，且 Android 构建号更高。

[Previous stable · Предыдущая стабильная версия · 上一稳定版本: v2.27.5](https://github.com/quiitar/MonetBox/releases/tag/v2.27.5)

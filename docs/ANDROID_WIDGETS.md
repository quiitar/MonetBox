# MonetBox home-screen widgets · Виджеты · 桌面小组件

## English

Add **MonetBox · Control** (1×1) or **MonetBox · Station** (resizable) from your
Android launcher's widget picker. The editor previews the real launcher layout
and lets each widget independently select its surface (system, light, dark,
AMOLED), accent (wallpaper or one of MonetBox's six colors), Classic or Signal
shape, layout style (Standard, Mosaic, Console), and whether the Station displays connection status. The new styles are opt-in. Very narrow or large-text hosts use the proven standard layout without losing the selected style. The preview follows
the launcher-reported size and current orientation. Station keeps two controls
after shrinking below its text layout threshold, as long as two 48dp touch
targets fit. Very small hosts show only VPN control; enlarge the Station for
its appearance shortcut. Launchers supporting reconfiguration expose the editor
through the widget's context menu. Older launchers may require removing and
re-adding the compact widget. A dense launcher grid may provide a smaller
1×1 target than 48dp; the entire compact widget remains tappable.

The Signal contour uses static poses from the existing MonetBox hero. A widget
cannot run the app's continuous morph animation; its shape and colors update
on connection transitions and system/widget redraw events. System and wallpaper
colors refresh when Android dispatches configuration/size or widget-update
events, or MonetBox's service-side process next starts or redraws. Force-stopping
the app can freeze the last launcher frame until the app or widget next runs.
No periodic polling or network probes are added.

A connected widget uses the Stop glyph; a disconnected one uses Play. A tap
uses the existing private QuickActionActivity and the ordinary Android VPN
consent path. There is no toggle ambiguity on a delayed launcher frame:
an old Connect tap cannot become a Disconnect tap. In-flight transitions show a
pending glyph and do not initiate another action. No subscription URLs, IP
addresses, node names, credentials, or diagnostic history are displayed.

## Русский

Добавь на рабочий стол **MonetBox · Переключатель** (1×1) или
**MonetBox · Станция** (с изменяемым размером). Для каждого виджета отдельно
выбираются тема, акцент (цвет обоев Android 12+ или один из шести цветов
MonetBox), форма «Сигнал» или «Классика», стиль «Стандартный», «Мозаика» или «Пульт» и отображение состояния на «Станции». Новые стили выбираются явно. При узкой сетке или большом тексте используется стандартная раскладка; выбранный стиль сохраняется.
Предпросмотр учитывает размер и ориентацию виджета. В небольшой «Станции»
остаются две кнопки, если обе помещаются. Если места хватает лишь на управление
VPN, увеличь «Станцию», чтобы открыть оформление. Современные лаунчеры также
позволяют настроить виджет долгим нажатием. В старом лаунчере компактный
виджет можно удалить и добавить с новым оформлением. Размер области нажатия
1×1 зависит от сетки лаунчера; нажимать можно на весь виджет.

Форма меняется по фактическому состоянию VPN, без фонового опроса и постоянной
анимации. Изменения системной темы/обоев применяются при следующей перерисовке
или запуске сервисного процесса. После принудительной остановки приложения
лаунчер может сохранить старый кадр до следующего обновления виджета.
Подключение использует уже существующее системное согласие Android. В виджете
нет имён узлов, адресов, ссылок подписок и других приватных данных.

## 简体中文

从 Android 桌面小组件列表添加 **MonetBox · 控制**（1×1）或
**MonetBox · 控制站**（可调整大小）。每个组件可分别选择外观、强调色、
信号或经典形状、标准或拼贴或控制台布局；控制站可显示或隐藏状态。新布局需要主动选择，尺寸过小或字体过大时使用标准布局，但不会丢失所选样式。预览匹配桌面提供的尺寸和当前方向。
空间不足时，控制站仅显示按钮；若只能显示 VPN 控制按钮，请放大组件进行外观设置。
支持重新配置的桌面可通过长按设置；旧版桌面可能需要重新添加小型组件。
1×1 组件的点击区域取决于桌面网格，整个组件均可点击。

组件根据真实 VPN 状态更新，不会后台定时轮询，不会显示订阅地址、节点名称、
凭据或历史记录。连接沿用 Android 原有 VPN 授权界面。系统颜色在下一次组件
重绘时更新。

## Verification

Pure JVM tests in `WidgetDesignTest.kt` exercise per-instance persistence,
deletion, overlapping restore ID remapping, malformed IDs/configurations,
write failure, stale-safe explicit actions, adaptive sizes, and contrast
across the six accent seeds, wallpapers, and surface modes. The implementation
uses standard API-24 RemoteViews; dynamic wallpaper color access is API-31 gated.

A physical launcher check is still required: place both widgets, add two
independently customized copies, cancel initial configuration, change one
copy and remove it, resize/rotate the Station, test larger font scales and
TalkBack, check wallpaper and dark-mode changes, then test permission grant,
permission denial, connect/disconnect and app close/reopen. The OS/launcher
determines actual grid dimensions and reconfiguration affordances.

The compact/expanded native widget concept was inspired by [Lumen's Android
widgets](https://github.com/krambovic/Lumen/tree/2006d2b650f3337a3d512c4aa84e1a01bc256ca9/android/app/src/main/java/com/lumen/app/widget)
(GPL-3.0). Widget implementation, appearance editor and rendering are native
MonetBox code; the Signal curves and action glyphs use MonetBox's own designs.

# MonetBox — «Линия маршрута»
Дизайн-концепция и критерии приёмки · 27 декабря 2026

База: stable v2.27.3, дерево a1538698a362d2c2b9588cfcb306276888db9a37 (tag 999cc73d2ab28f73a549fdf533bcf050e12b5fa0). Референс: Zefir 4bf5f5a9f2211ee407fafd808e7fb41a7265988e. Шесть независимых ревью GPT‑6.2‑sol, ultra. Это концепция, а не новая сборка; данные на макетах демонстрационные. Цвета макетов являются примерами ролей, не захардкоженными значениями для приложения.

## Направление
**A — «Линия маршрута» (рекомендуем).** Один узнаваемый эмоциональный центр — M-кнопка и её реальное состояние, компактный маршрут ближе к большому пальцу, нейтральное окружение. Управление VPN, выбор узла и импорт не теряются в статистике. Motion усиливает действие, затем интерфейс замирает.

**B — «Пульт маршрутов».** Сначала выбранная подписка, сервер, метрики, широкая CTA над доком. Сильнее при сотнях узлов, но теряет фирменную доминанту. Берём только идею ясной структуры списка, не композицию Главной.
Из Zefir: поэтапный импорт, видимые способы ввода, разделение задач и форма, меняющаяся при реальном состоянии. Не берём цвета, ассеты, Kotlin-код, вращение от трафика и искусственную задержку успеха. У Zefir GPL-3.0-only, при будущем переносе реализации нужна атрибуция; концепция использует оригинальный Flutter/MonetBox визуальный язык.

## Визуальная система
Сохраняем существующие Onest, M-монограмму, Monet, ручные палитры, настоящий AMOLED #000. ColorScheme: нейтральные surface/low для списков, high для pill-шапок/дока, primary/onPrimary для главного CTA, primaryContainer/onPrimaryContainer у подтверждённого выбора. Ошибка — errorContainer + текст и пиктограмма. Акцент не на каждом заголовке. Onest статус 28–32sp, экран 22–24sp, действие 16–18sp, вторичное 13–14sp; tabularFigures. Шапка 48dp, действия ≥48dp. Карточки 24–28dp, островки край 24/стык 6/зазор 3dp. 320dp при 1.7× — компоновка растёт/перестраивается, не уменьшает ключевой текст через FittedBox.
Контраст конечных и промежуточных кадров: в фактической light/dark ThemeData.lerp агент вычислил 16.17→1.07→15.02:1. Яркость переключать атомарно парой ролей; оттенки анимировать только при читаемом промежуточном контрасте. Проверять 0/.25/.5/.75/1. Текст ≥4.5:1, значимые пиктограммы ≥3:1.
Код-кандидаты: main.dart:747–765, expressive_theme.dart, expressive_top_bar.dart:302–346, expressive_vpn_button.dart:373–398, device_identity_screen.dart:725–757.

## Главная
Pill-шапка MonetBox + постоянная кнопка режима маршрутизации; сейчас она меняет смысл на пинг при подключении (home_screen.dart:1347–1378). Пинг перенести в контекст маршрута/узлов. Главный переключатель 176–184dp, compact 144–152dp; своя M, squircle покоя → cookie подтверждения, без изменения hitbox при морфе. Статус и доступное действие сразу отражают реальную фазу, «Отменить» только если уже поддерживается.
Порядок: действие → статус → блокирующая ошибка / маршрут → трафик (за сеанс). На 320×620/640 маршрут обычной длины доступен без скролла, трафик уступает. Текущий layout-тест вызывает ensureVisible(route), а не проверяет first fold. Офлайн не притворяться, что есть активный узел. Смена маршрута — существующая шторка и текущий селектор, pending отдельно, галка прежнего выбора до подтверждения activeInGroup. Сохранить guard groupAtOpen/nodeSet. При busy тот же тап не должен открывать детали JSON. Ошибка рядом со статусом до следующей попытки, без дублирования toast. Док — три постоянные подписанные зоны, один подвижный индикатор; hidden focus/tickers исключены.
Файлы: vpn_dashboard_view.dart, expressive_vpn_button.dart, expressive_dashboard.dart, home_screen.dart, dashboard_routes.dart, traffic_bar.dart, home_connection_notices.dart, expressive_home_tabs.dart.

## Серверы
Внутри той же вкладки: явно «Узлы | Источники», независимый scroll/search/focus. Узлы по умолчанию при наличии маршрутов; Add/deep link/импорт/пустой экран — источники. У узлов поиск и тест задержки, у источников добавление/обновление, папки/ручные/цепочки и канонический порядок. Сейчас sources cards до nodes (subscriptions_screen.dart:1720–1738) заставляют скроллить. Не переставлять список во время пакетного ping (node_list_presenter.dart:305–347 уже замораживает порядок). Различать offline/selectable/switching, подтверждённая галка не скачет; детали отдельным действием. Пинг: «Не измерено», «Нет ответа», приблизительный ≈ с объяснением, не выдуманные промежуточные числа. Автовыбор «быстрейший» только при такой политике. Quota и срок только из фактов провайдера; ошибка обновления сохраняет последние данные/время и повтор. Шторка адаптивна к IME/SafeArea/тексту, не фикс. 75% устройства.
Файлы: subscriptions_screen.dart, dashboard_routes.dart, node_list_presenter.dart, subscription_detail_screen/widgets/*, subscription_import_sheet.dart.

## Настройки
Основное: внешний вид, профиль устройства, адаптеры сообщества. Подключение: раздельный туннель и маршрут. Приложение: обновления (текущий канал), продвинутые (все существующие технические пути). Поиск по реальным путям, не запускает сеть. Appearance: яркость vs палитра отдельно, preview реальных токенов, swatch с именем, все прежние настройки сохранены. На крупном шрифте сперва контролы.
HWID: компактная строка состояния; значение выделяемое в LTR, копирование/импорт с полным шрифтом, в столбик если тесно, «Скопировано» 1.5s без прыжка; замена с текущим подтверждением. Не показывать старые фактические заголовки как текущие. Адаптеры: источник/версия/дата, кэш при ошибке, активный адаптер только после действия. OTA: stable/beta явно сохранён, открытие/смена канала не начинают сеть, старый download недоступен во время смены.
Файлы: settings_hub_screen.dart, app_settings_screen/widgets/appearance_tab.dart, device_identity_screen.dart, payload_catalog_screen.dart, update_status_row.dart, update_status_sheet.dart.

## Первый запуск
1. Привет: M, «Твой маршрут. Твои правила», Настроить, быстрый «Уже есть подписка? Добавить сервер» прямо к шагу 3, Пропустить. Нет фейковой VPN-кнопки.
2. Тема: четыре режима яркости отдельно, цвета устройства/именованные палитры, живое превью; Далее / Оставить как есть. Back сохраняет черновик в сессии.
3. Сервер: одна поверхность существующего импорта вместо поле→полный SubscriptionsScreen→другая форма (onboarding_screen.dart:557–617, home_screen.dart:505–537). Вставить только после тапа и показать review; ручной ввод, QR при камере, файл и другие способы. HWID компактно до запроса. Add disabled пока ввода нет, явное подтверждение перед сетью. Сырой URL/token не в ошибках/toast/log/semantics (paste_dialogs.dart:35–38). Не автоподключать VPN.
В последнем шаге «Добавлено N серверов · VPN ещё не включён» только при подтверждённых узлах. Сохранено но не загружено — отдельный статус, повтор того же ID; неизвестность не равна нулю. Отмена/Back не стирают черновик. Продолжить без серверов сохраняет тему; Пропустить настройку не сохраняет draft, но ранее явно добавленная подписка остаётся.
Happ-only: точный typed recommendHappAdapter → «Посмотреть адаптер Happ» → действующая форма happ-android → сохранение без fetch → явное обновление того же ID с существующим подтверждением перенаправления. Не подменять это любым сетевым сбоем. happ:// ввода — отдельная ветвь парсера. Никакой автоматической подмены HWID, URL или адаптера.
Файлы: onboarding_screen.dart, onboarding_appearance.dart, home_screen.dart, provider_adapter_hint.dart, subscriptions_screen.dart, paste_dialogs.dart, clipboard_analysis.dart, qr_scan_screen.dart, docs/spec/features/020-APP_SHELL/FUNCTIONS/first-run.md.

## Хореография — «Тихий импульс»
Единый ExpressiveMotion. Press 95ms (герой .94, остальные .97), возврат 190ms bounce .10; spatial quick 250ms bounce ≤.12; ограниченный room/sheet 320/260ms; effects 170ms монотонные, без отскока. Retarget от текущих позиции/velocity, не блокируя ввод. Android вложенные экраны — platform PredictiveBackPageTransitionsBuilder и настоящий gesture, не имитация.
- VPN: истинный state сразу, один подтверждённый тактильный отклик + ≤1.035 settle; один pending breath до 2.4s, амплитуда ≤1.6%, затем static; отмена/error reverses текущую форму без ложного успеха. Не replay при resume/внешнем состоянии. ClipPath/InkWell сейчас меняет hitbox; зафиксировать интерактивную область.
- Док: три таргета фиксированы, индикатор пружина до 6dp stretch; до 12dp fade-through; один haptic на реальную смену. Hidden focus/semantics/tickers excluded; последнее намерение побеждает.
- Онбординг/импорт: 180–250ms, до 12dp направленно, progress и CTA стабильны; entering key и RTL, не mutable _link. IME нативная; без second animation/автозапроса.
- Refresh вращается во время видимого запроса и мягко доходит до нуля; пинг/галочка резервируют место (ExpressiveRouteRow t>0 сегодня вызывает reflow). Progress только реальные данные; нет прыжков. Шторки/раскрытия bounded spring, фокус. HWID мягкий inline feedback.
- Reduced motion: snap без перемещения, пульса, ожидания; hidden/background/modal декоративные тикеры выключены. В покое ноль декоративных кадров, реальный session timer отдельно.
Файлы: ui/motion/expressive_motion.dart, expressive_theme.dart:325–330, expressive_vpn_button.dart:139–171 /331–342, expressive_home_tabs.dart, expressive_widgets.dart, subscription_import_sheet.dart.

## Приоритет и приёмка
P0: доступность, контраст в переходах, неизменная роль действий/hitbox, настоящие статусы, predictive back, отсутствие тайного импорта и утечки токена, route first fold, остановка декоративных тикеров. P1: режимы узлов/источников, shared import, поиск настроек, состояния HWID/адаптеров/OTA. P2: фирменные форма/импульс, типографика и детали. Не менять ядро, sources.dart, payload resolution, HWID профиль, диплинки, urltest, sing-box-lx, сетевые/OTA контракты. Никаких новых пушей до отдельного решения.
- Один SHA с новыми кадрами: 390–400×840, 320×620/640/680 на 1.7× и системных insets, portrait/landscape, IME, RU/EN/ZH, forced RTL, light/dark/AMOLED/Monet warm/cool/low-chroma.
- Реальные Home+TrafficBar+SafeArea+dock, route hit-testable без scroll offline/connected; long Unicode полностью в деталях; нет overflow и уменьшения критических подписей; ≥48dp действия; промежуточный контраст. TalkBack один статус/результат, focus, клавиатура.
- Быстрые интеракции 0/16/80ms, Android API34+ back cancel/commit, reduced motion mid-op, background/resume, нет ghost/ложного успеха/декоративных тикеров; pumpAndSettle.
- 1000+ узлов, пакетные ping без перестановки, failure/cache/empty, смена группы/ошибка выбора; импорт empty clipboard, camera denial, точный Happ, отказ редиректа, retry одного ID, deferred deeplink once; OTA смена канала без сети/старого артефакта.
- Flutter analyze и полный flutter test; расширить dashboard_layout_test, dashboard_route_picker_test, expressive_vpn_motion_test, expressive_motion_interaction_test, home_tabs_integration_test, settings_shell_test, update_status_row_test, subscription_entry_quota_test.
- Physical Android 60/120Hz profile p95 UI/raster ≤16.7/8.33ms, tactile/gestures/TalkBack/камера/OTA реально проверить. Сейчас не тестировали новый APK или реальное устройство.
- Scorecard: 30% основные задачи, 25% доступность, 20% визуальная иерархия, 15% motion/performance, 10% регрессии; любой P0 блокирует релиз. Шесть независимых ревью кандидата, не усреднять блокер.

## Первичные источники
Material 3 Expressive: https://m3.material.io/get-started
Motion physics: https://m3.material.io/blog/m3-expressive-motion-theming
Color: https://m3.material.io/styles/color/the-color-system/
Android Accessibility: https://developer.android.com/design/ui/mobile/guides/foundations/accessibility
Flutter Accessibility: https://docs.flutter.dev/ui/accessibility/accessibility-testing
Flutter predictive back: https://docs.flutter.dev/release/breaking-changes/default-android-page-transition
Flutter Performance: https://docs.flutter.dev/tools/devtools/performance
Zefir: https://github.com/YouRooni/Zefir/tree/4bf5f5a9f2211ee407fafd808e7fb41a7265988e

## Дополнение оператора после согласования
18:01 МСК: «мне бы хотелось бы ещё добавить чендж лог как у материаллеса ... а так в целом делай, но мне бы хотелось более выразительный мд3». Проектируем встроенный журнал изменений с доступом из настроек/обновлений: выразительная версия, версия/ревизия vN (не надпись Beta N), группировка по версиям и категориям, раскрываемые изменения, RU/EN/ZH с честным fallback, офлайн исторические данные. Использовать фактические собственные сведения релиза и адаптировать приём Materialless, не переносить его чужие изменения/тексты/бренд и не изменять OTA-проверку. Усилить формы/правильное M3 движение и иерархию; не добавлять больше случайных плашек. Новые изменения локальны до отдельной команды публикации.

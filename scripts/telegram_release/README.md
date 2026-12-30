# MonetBox · Stable release announcements

## English

For a GitHub-only Stable release, select `skip_telegram` in the CI dispatch. This skips the entire Telegram job without changing the GitHub release or OTA manifest; an absent or invalid value is refused by the live poster. The default remains normal Stable announcements.

The existing CI announces **only a fresh, successful `stable-release` from `quiitar/MonetBox:main`**, after both the immutable GitHub release and `docs/latest.json` have been published. Beta/RC releases, ordinary commits, forks and workflow retries cannot post. The public destination is deliberately fixed to `@hackrealese`; it does not depend on a test-channel secret.

The first message is a 1200×630 original MonetBox banner, exact Russian release notes from the published release, full release/source/ARM64 links and `#monetbox #stable`. The second message is the verified universal APK (Android 7.0+, three ABIs) with SHA-256 and `#monetbox #apk #stable`, silently delivered. GitHub asset names and checksums retain the `LxBox` prefix for OTA compatibility; only the Telegram document name and caption use `MonetBox-vX.Y.Z-universal.apk`. The signed APK bytes are unchanged. No other APK is uploaded to Telegram. Onest fonts and the application icon come from existing licensed app assets.

### Set up Actions secrets

In **quiitar/MonetBox → Settings → Secrets and variables → Actions**, add:

| Secret | Value |
| --- | --- |
| `TG_BOT_TOKEN` (or `UPDATER_BOT`) | Telegram bot token; add the bot as an administrator with permission to post in `@hackrealese`. |
| `TG_API_ID` | Telegram API application ID, numeric. |
| `TG_API_HASH` | Telegram API application hash. |

Do not put the values in chat, git, or logs. No `TG_CHAT_ID` secret is required for automatic publication because the public channel is pinned. Missing secrets skip the optional job without changing GitHub release/OTA. Bot membership and channel identity are checked before any post.

The original tagged release, tag commit, four asset names/digests, `checksums.txt`, and downloaded universal APK bytes must all agree. Bot API and MTProto must resolve the same bot and numeric channel; the APK is uploaded before the banner is sent. Only read-only Bot API preflight operations retry bounded transient errors (up to three attempts, with rate-limit waits at most 20 seconds). Requests never follow redirects; neither message send is retried. The photo and document acknowledgements must match the verified channel; the document must also match the expected name and size.

The optional announcement cannot roll back GitHub Release/OTA. Before each send, the first-attempt runner writes an exclusive, local receipt. The Actions summary reports the observed state and the receipt is retained as the `monetbox-telegram-receipt-<run-id>-<attempt>` artifact for 30 days when uploaded successfully. It contains public release metadata, the APK SHA-256, a hash of the resolved numeric channel and confirmed message IDs, but no credentials.

| Receipt stage | Meaning |
| --- | --- |
| `not_sent` | No message send initiated by this receipt; preflight or upload may have failed. |
| `banner_pending` | Banner delivery unknown; inspect the channel. |
| `banner_confirmed` | Banner acknowledged; APK send not yet initiated. |
| `apk_pending` | Banner acknowledged; APK delivery unknown. |
| `complete` | Both message IDs verified and checkpointed. |

First-attempt only and the receipt are duplicate-prevention safeguards, not a shared cross-run ledger or an exactly-once guarantee. A missing receipt/artifact, a lost response, or a successful GitHub workflow does **not** prove Telegram delivery. The optional job reports failures/ambiguity explicitly in its summary and annotations; review those rather than the overall workflow result. Manually inspect the channel and original receipt before any recovery; never resend both posts automatically. There is no replay/resume command. A dry run neither creates nor consumes a delivery receipt.

### Resonance artwork selection

The optional selector uses the verified `published_at` in UTC, never the retry date. It shares the reviewed Materialless holiday calendar (New Year, Christmas, Lunar New Year from the Hong Kong Observatory's 2026–2100 table, Valentine's Day, 8 March, April Fools, Western/Eastern Easter and Halloween). Holiday releases never consume an ordinary rotation position.

Ordinary Stable releases after the exact anchor v2.27.5 (release ID `502827594`, `2026-12-29T18:22:31Z`) are sorted by publication instant then numeric release ID. In succession, seven positions in round 1, seven in round 2, seven in round 3, then repeat. No weekday dependency; drafts, prereleases, non-canonical tags and holidays do not count. A published ordinary Stable counts even if its optional Telegram post was skipped or failed. The read-only paginated release list is reduced to `id, tag_name, published_at, draft, prerelease`, and the anchor/current release must match. Incomplete/malformed history or invalid current timestamp falls back to the original banner without dropping the release announcement. This is a deterministic plan over GitHub's published release history, not a mutable counter or a delivery ledger.

The optional Resonance renderer uses the selected artwork and its exact verified metadata (source JPEG SHA-256, byte length, layout side and palette), and composes the real release version with the existing Onest fonts. The selected asset must be a 1200×630 RGB JPEG; the final banner must be a valid 1200×630 RGB PNG. If the selected artwork or renderer is missing, corrupt, or fails validation, the unchanged original banner is rendered instead. This does not select a different numbered card or change the release sequence. The selector and original fallback work even without the optional collection present. An optional `--release-history path.json` lets the dry run calculate and render the same selection offline. The complete collection has 21 numbered text-free JPEGs and three `round-*.json` manifests under `resonance_art/`, plus eight named holiday JPEGs and two `holidays-*.json` manifests under `resonance_holiday_art/`. The offline CI gate validates every source, every selected render, dynamic version placement and fallback using only the already pinned Pillow dependency.

### Offline check / dry run

Render one reviewed card without a release or transport (indices are zero-based, and wrap after 21):

```sh
python3 scripts/telegram_release/resonance_banner.py --tag v2.27.5 --index 0 \
  --output /tmp/monetbox-resonance.png --strict-artwork
python3 scripts/telegram_release/resonance_banner.py --tag v2.27.5 --theme halloween \
  --output /tmp/monetbox-halloween.png --strict-artwork
```

From the repository root, with the exact stable release API JSON, direct tag-ref JSON, downloaded `checksums.txt` and universal APK in `./release-assets`:

```sh
python3 -m pip install -r scripts/telegram_release/requirements.txt
python3 -m unittest discover -s scripts/telegram_release -p 'test_*.py'
python3 scripts/telegram_release/poster.py --tag v2.27.4 --commit "$(git rev-parse v2.27.4)" \
  --release-json release-assets/release.json --tag-ref-json release-assets/tag-ref.json \
  --assets-dir release-assets --banner /tmp/monetbox-banner.png --dry-run
```

The dry run verifies real files and renders both captions plus the banner. It requires no Telegram credentials and never calls Telegram or GitHub. It does not backfill an existing release.

## Русский

Чтобы выпустить Stable только на GitHub, включите `skip_telegram` при запуске CI. Весь шаг Telegram будет пропущен, релиз и OTA-манифест не изменятся. По умолчанию обычная автопубликация Stable сохранена.

CI публикует **только новый успешно завершённый Stable-релиз `quiitar/MonetBox:main`** после GitHub Release и обновления OTA-манифеста. Beta/RC, обычные коммиты и повторные попытки workflow публикацию не запускают. Канал `@hackrealese` закреплён явно; старый тестовый канал не используется.

Два сообщения: фирменный баннер с русским ченджлогом и кнопками GitHub/ARM64/исходники, затем беззвучная отправка universal APK с SHA-256. В обоих сообщениях присутствует `#monetbox`. Все архитектуры доступны на GitHub, где префикс LxBox и контрольные суммы сохранены для OTA. В Telegram имя документа и подпись используют `MonetBox-vX.Y.Z-universal.apk`; содержимое подписанного APK не меняется.

Добавьте в Actions secrets именно репозитория MonetBox `TG_BOT_TOKEN` (или `UPDATER_BOT`), `TG_API_ID`, `TG_API_HASH`; значения не публикуйте. У бота должны быть права администратора на публикацию в новом канале. При отсутствии секретов Telegram пропускается, GitHub/OTA продолжают работать. Проверку формата и баннера можно выполнить командой `--dry-run` выше без отправки. Отправка инициируется только в первой попытке стабильного workflow. Bot API и MTProto проверяют одного и того же бота и числовой ID канала. Повторяются только безопасные проверки (не более трёх попыток, ожидание rate-limit не более 20 секунд); редиректы и повторная отправка сообщений отключены. APK загружается до публикации баннера, а подтверждения сообщений проверяются по каналу, ID и метаданным документа.

До каждой отправки сохраняется локальная квитанция: `not_sent` (вызов отправки не начат), `banner_pending` (исход неизвестен), `banner_confirmed` (баннер подтверждён, APK ещё не отправлялся), `apk_pending` (баннер подтверждён, исход APK неизвестен), `complete` (оба сообщения подтверждены). Артефакт `monetbox-telegram-receipt-<run-id>-<attempt>` хранится 30 дней при успешной загрузке. Секретов в нём нет. Смотрите итог Telegram в Actions summary и аннотациях, а не только общий статус GitHub Release. Квитанция не является общим журналом между запусками и не гарантирует доставку ровно один раз; её отсутствие не доказывает отсутствие постов. Перед ручным восстановлением проверьте канал и исходную квитанцию. Не перезапускайте обе отправки автоматически. Dry run не создаёт квитанцию.

План выбора оформления использует проверенный `published_at` в UTC и общие праздничные правила Materialless. Праздники, черновики, Beta/RC и неканонические теги не двигают очередь. Обычные опубликованные Stable после v2.27.5 (ID `502827594`, `2026-12-29T18:22:31Z`) сортируются по времени публикации, затем ID. Семь позиций первого круга, семь второго, семь третьего, затем повтор, без привязки к дню недели. Даже Stable без поста в Telegram учитывается. Некорректная или недоступная история не блокирует анонс; используется оригинал. Для выбранного оформления Resonance проверяются SHA-256, размер, JPEG 1200×630 RGB и метаданные; поверх него выводится фактическая версия шрифтом Onest. Готовый баннер проверяется как PNG 1200×630 RGB. При отсутствии или повреждении оформления используется неизменённый оригинальный баннер, а не следующая карточка. `--release-history path.json` позволяет проверить выбор и рендер офлайн.

## 简体中文

如只在 GitHub 发布稳定版，请在 CI 手动运行时勾选 `skip_telegram`。Telegram 作业将完全跳过，不影响 GitHub Release 或 OTA 清单；默认保留稳定版自动通知。

现有 CI 仅在 `quiitar/MonetBox:main` 的全新 Stable 发布和 OTA 清单均成功后，向 `@hackrealese` 发布两条消息：MonetBox 品牌横幅、俄语更新日志及 GitHub/ARM64 链接，然后静默发送经过 SHA-256 验证的通用 APK。两条消息均带 `#monetbox` 标签。GitHub 文件名和校验和保留 `LxBox` 前缀以兼容 OTA；仅 Telegram 文件名和标题使用 `MonetBox-vX.Y.Z-universal.apk`，签名后的 APK 字节不变。Beta/RC、普通提交、分叉及重试不会自动发帖。

请在 MonetBox 仓库的 GitHub Actions Secrets 中设置 `TG_BOT_TOKEN`（或 `UPDATER_BOT`）、`TG_API_ID`、`TG_API_HASH`，并赋予机器人频道发帖权限。不要公开凭证。缺少凭证仅跳过 Telegram；GitHub/OTA 不受影响。使用上方 `--dry-run` 命令可离线验证文件和横幅，不会发送真实消息。Bot API 与 MTProto 必须验证同一机器人和频道。仅只读预检允许有限重试（最多三次，限流等待不超过 20 秒）；不跟随重定向，不重试消息发送。先上传 APK，再发布横幅，并验证消息确认、频道以及文件名和大小。

每次发送前写入独占本地收据：`not_sent`（未启动消息发送）、`banner_pending`（横幅结果未知）、`banner_confirmed`（横幅确认，尚未启动 APK 发送）、`apk_pending`（横幅已确认，APK 结果未知）、`complete`（两条消息均确认）。成功上传的 `monetbox-telegram-receipt-<run-id>-<attempt>` 工件保留 30 天，不包含凭证。请查看 Actions 摘要及注释中的 Telegram 结果，而非只看 GitHub Release 成功状态。收据不是跨运行的共享账本，不能保证恰好发送一次；缺失收据也不表示没有发帖。人工恢复前应检查频道和原始收据，不要自动重新发送两条消息。Dry run 不创建收据。


横幅选择计划使用已验证的 UTC `published_at`，沿用 Materialless 的节日历法。节日、草稿、Beta/RC 及非规范标签不会推进普通序列。从 v2.27.5（发布 ID `502827594`，`2026-12-29T18:22:31Z`）后，普通已发布 Stable 按发布时间和数字 ID 排序，每轮七个位置，共三轮，然后循环，与星期无关。即使 Telegram 跳过或失败，普通已发布 Stable 也计入序列。读取历史失败或数据无效时回退，不阻止发布。Resonance 使用选定的经过 SHA-256、字节大小和布局元数据验证的 1200×630 RGB JPEG，并通过现有 Onest 字体绘制实际版本号。最终横幅必须是有效的 1200×630 RGB PNG。选定素材或渲染器缺失、损坏或校验失败时，保留原始横幅，而不是选择下一张。可使用 `--release-history path.json` 离线验证选择和渲染。

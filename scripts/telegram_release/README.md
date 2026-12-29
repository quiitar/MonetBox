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

The original tagged release, tag commit, four asset names/digests, `checksums.txt`, and downloaded universal APK bytes must all agree. The bot uploads the APK before publishing the banner to reduce partial announcements. No Telegram send is blindly retried, and the optional announcement cannot roll back a GitHub release. First-attempt only is an intentional duplicate prevention gate: if a stable release completes on a retry, or either Telegram send has an uncertain outcome, review the channel before a manual recovery. Do not rerun both posts.

### Offline check / dry run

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

Добавьте в Actions secrets именно репозитория MonetBox `TG_BOT_TOKEN` (или `UPDATER_BOT`), `TG_API_ID`, `TG_API_HASH`; значения не публикуйте. У бота должны быть права администратора на публикацию в новом канале. При отсутствии секретов Telegram пропускается, GitHub/OTA продолжают работать. Проверку формата и баннера можно выполнить командой `--dry-run` выше без отправки. Отправка инициируется только в первой попытке стабильного workflow: при сбое не перезапускайте все сообщения, сначала проверьте, что уже пришло в канал.

## 简体中文

如只在 GitHub 发布稳定版，请在 CI 手动运行时勾选 `skip_telegram`。Telegram 作业将完全跳过，不影响 GitHub Release 或 OTA 清单；默认保留稳定版自动通知。

现有 CI 仅在 `quiitar/MonetBox:main` 的全新 Stable 发布和 OTA 清单均成功后，向 `@hackrealese` 发布两条消息：MonetBox 品牌横幅、俄语更新日志及 GitHub/ARM64 链接，然后静默发送经过 SHA-256 验证的通用 APK。两条消息均带 `#monetbox` 标签。GitHub 文件名和校验和保留 `LxBox` 前缀以兼容 OTA；仅 Telegram 文件名和标题使用 `MonetBox-vX.Y.Z-universal.apk`，签名后的 APK 字节不变。Beta/RC、普通提交、分叉及重试不会自动发帖。

请在 MonetBox 仓库的 GitHub Actions Secrets 中设置 `TG_BOT_TOKEN`（或 `UPDATER_BOT`）、`TG_API_ID`、`TG_API_HASH`，并赋予机器人频道发帖权限。不要公开凭证。缺少凭证仅跳过 Telegram；GitHub/OTA 不受影响。使用上方 `--dry-run` 命令可离线验证文件和横幅，不会发送真实消息。发生部分或不确定的发送结果时，应先检查频道，避免重复发布。

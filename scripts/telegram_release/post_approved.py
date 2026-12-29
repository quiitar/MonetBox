"""One explicitly approved introduction, separate from ordinary release announcements."""
from __future__ import annotations

import argparse
import asyncio
import json
import logging
import os
import sys
from pathlib import Path

from poster import (
    CHAT, TelegramBot, apk_caption, file_sha, require,
    validate_caption, verify_release,
)

HERE = Path(__file__).resolve().parent
BRANCH = "refs/heads/post/monetbox-v2.27.5-intro-approved"
TAG = "v2.27.5"
COMMIT = "4321a04a0ce83bbc50c60d8ae80592a07265bee2"
BANNER_SHA = "df1189951f16d82f04f099c836bd34f4ad6d7fec148a8ed32f9424bd0550927b"
INTRO_SHA = "3bbf4703e5268205669ba2a08873c59da25bd42bccf3ca4ff61daa197b6a60ad"

def load_approved(payload, banner):
    require(file_sha(payload) == INTRO_SHA, "Approved introduction differs")
    approved = json.loads(Path(payload).read_text(encoding="utf-8"))
    require(approved["tag"] == TAG and approved["commit"] == COMMIT
            and approved["banner_sha256"] == BANNER_SHA
            and file_sha(banner) == BANNER_SHA, "Approved banner/version differs")
    caption = validate_caption(approved["caption"])
    keyboard = approved["keyboard"]
    require(keyboard == [
        [{"text": "Скачать APK", "url": "https://github.com/quiitar/MonetBox/releases/latest"},
         {"text": "Исходный код", "url": "https://github.com/quiitar/MonetBox"}],
        [{"text": "Быстрый старт", "url": "https://github.com/quiitar/MonetBox/blob/main/docs/QUICK_START.ru.md"},
         {"text": "Community Payloads", "url": "https://github.com/quiitar/community-payloads"}],
    ], "Approved buttons differ")
    return caption, keyboard

def require_first_dispatch():
    require(
        os.environ.get("GITHUB_REPOSITORY") == "quiitar/MonetBox"
        and os.environ.get("GITHUB_REF") == BRANCH
        and os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch"
        and os.environ.get("GITHUB_RUN_ATTEMPT") == "1"
        and os.environ.get("APPROVED_INTRO") == "true",
        "Not the approved first-run dispatch",
    )

async def deliver(bot, client, peer, banner, apk, digest, caption, fcaption, keyboard, peer_id):
    require(file_sha(apk) == digest, "APK changed before upload")
    uploaded = await client.upload_file(str(apk), file_name=Path(apk).name)
    require(file_sha(apk) == digest and file_sha(banner) == BANNER_SHA,
            "Approved assets changed during upload")
    photo_id = bot.send_photo(banner, caption, keyboard)
    print(f"PHOTO_MESSAGE_ID={photo_id}", flush=True)
    # Once the photo is posted, never retry the pair. A partial failure
    # requires inspecting confirmed delivery before any new action.
    try:
        msg = await client.send_file(peer, uploaded, caption=fcaption,
                                     parse_mode="html", force_document=True, silent=True)
        from telethon import utils
        require(type(msg.id) is int and msg.id > photo_id
                and utils.get_peer_id(msg.peer_id) == peer_id
                and msg.document is not None
                and msg.document.size == Path(apk).stat().st_size,
                "APK acknowledgement mismatch")
        print(f"APK_MESSAGE_ID={msg.id}", flush=True)
    except Exception:
        raise RuntimeError("Possible partial publication; do not retry") from None

async def publish(banner, apk, digest, caption, fcaption, keyboard):
    from telethon import TelegramClient, utils
    from telethon.sessions import MemorySession
    import cryptg
    token = os.environ.get("TG_BOT_TOKEN", "")
    api_id = os.environ.get("TG_API_ID", "")
    api_hash = os.environ.get("TG_API_HASH", "")
    require(bool(token and api_id.isdecimal() and api_hash), "Telegram credentials missing")
    bot = TelegramBot(token)
    chat_id = bot.resolve()
    client = TelegramClient(MemorySession(), int(api_id), api_hash,
        request_retries=0, connection_retries=0, auto_reconnect=False,
        flood_sleep_threshold=0)
    try:
        await client.start(bot_token=token)
        peer = await client.get_input_entity(CHAT)
        require(utils.get_peer_id(peer) == chat_id, "Telegram peer mismatch")
        await deliver(bot, client, peer, banner, apk, digest, caption, fcaption, keyboard, chat_id)
    finally:
        await client.disconnect()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets-dir", type=Path, required=True)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    logging.disable(logging.CRITICAL)
    try:
        caption, keyboard = load_approved(HERE / "approved_intro.json", HERE / "approved_banner.png")
        folder = args.assets_dir
        release = json.loads((folder / "release.json").read_text())
        ref = json.loads((folder / "tag-ref.json").read_text())
        latest = json.loads((folder / "latest-release.json").read_text())
        require(latest.get("id") == release.get("id") and latest.get("tag_name") == TAG,
                "Approved latest-release button does not resolve to 2.27.5")
        apk, digest = verify_release(TAG, COMMIT, release, ref, folder)
        fcaption = apk_caption(TAG, apk.stat().st_size, digest)
        if args.dry_run:
            print("DRY RUN — no Telegram requests")
            print(caption)
            print(json.dumps(keyboard, ensure_ascii=False))
            print(fcaption)
            return 0
        require_first_dispatch()
        asyncio.run(publish(HERE / "approved_banner.png", apk, digest, caption, fcaption, keyboard))
        return 0
    except Exception:
        # Never disclose credentials, response bodies, or request URLs.
        print("Approved intro was not fully verified as delivered. Inspect message IDs; do not retry automatically.", file=sys.stderr)
        return 1

if __name__ == "__main__":
    raise SystemExit(main())

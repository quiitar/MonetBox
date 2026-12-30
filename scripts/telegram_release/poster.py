"""Verify one immutable MonetBox Stable GitHub release and publish two Telegram posts.

No network in dry-run. No retries of either Telegram send: uncertain delivery
must be reviewed manually rather than risk a second channel announcement.
"""
from __future__ import annotations

import argparse
import asyncio
import hashlib
import html
import json
import logging
import os
import re
import sys
import tempfile
import time
from contextlib import suppress
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

from banner import generate_banner, ROOT, TAG, SIZE
from delivery_receipt import DeliveryError, DeliveryReceipt, positive
from artwork_selection import select_artwork

REPO = 'https://github.com/quiitar/MonetBox'
CHAT = '@hackrealese'
VARIANTS = ('arm64-v8a', 'armeabi-v7a', 'x86_64', 'universal')
CAPTION_LIMIT = 1024
SHA256 = re.compile(r'[a-f0-9]{64}\Z')
SHA1 = re.compile(r'[a-f0-9]{40}\Z')
INLINE = re.compile(r'(`[^`\n]+`|\*\*[^*\n]+\*\*|\[[^\]\n]+\]\(https://[^\s)]+\))')
RU = re.compile(r'<details(?:\s+open)?>\s*<summary>Русский</summary>\s*(.*?)\s*</details>',re.S)


def require(condition, message):
    if not condition: raise ValueError(message)


def stable_tag(tag):
    require(isinstance(tag,str) and len(tag)<=24 and TAG.fullmatch(tag),'Only canonical stable tags are accepted')
    return tag


def release_url(tag): return f'{REPO}/releases/tag/{stable_tag(tag)}'

def asset_url(tag,name): return f'{REPO}/releases/download/{stable_tag(tag)}/{name}'

def apk_name(tag, variant='universal'):
    require(variant in VARIANTS,'Unexpected APK variant')
    return f'LxBox-{stable_tag(tag)}-{variant}.apk'

def telegram_apk_name(asset_name):
    # GitHub/OTA keep the legacy asset name. Only the Telegram document name changes.
    match = re.fullmatch(r'LxBox-(v[0-9.]+)-universal\.apk', asset_name)
    require(match is not None, 'Unexpected universal APK filename')
    return f'MonetBox-{stable_tag(match[1])}-universal.apk'


def file_sha(path):
    with Path(path).open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()


def _https(url):
    try:
        p=urlsplit(url)
        return p.scheme=='https' and bool(p.hostname) and p.username is None and p.password is None and not any(ord(c)<33 for c in url)
    except ValueError: return False


def escape(value): return html.escape(str(value),quote=True)


def inline(source):
    pieces=[]; pos=0
    for match in INLINE.finditer(source):
        pieces.append(escape(source[pos:match.start()])); token=match[0]; pos=match.end()
        if token.startswith('`'): pieces.append('<code>'+escape(token[1:-1])+'</code>')
        elif token.startswith('**'): pieces.append('<b>'+escape(token[2:-2])+'</b>')
        else:
            label,url=token[1:-1].split('](',1)
            pieces.append(f'<a href="{escape(url)}">{escape(label)}</a>' if _https(url) else escape(token))
    pieces.append(escape(source[pos:])); return ''.join(pieces)


class _CaptionParser(HTMLParser):
    def __init__(self): super().__init__(convert_charrefs=False); self.stack=[]
    def handle_starttag(self,tag,attrs):
        if tag in ('b','i','code'): require(not attrs,'Unexpected attribute')
        elif tag=='a': require(len(attrs)==1 and attrs[0][0]=='href' and _https(attrs[0][1]),'Unsafe link')
        elif tag=='blockquote': require(attrs==[('expandable',None)] and 'blockquote' not in self.stack,'Invalid quote')
        else: raise ValueError('Unsupported Telegram HTML tag')
        self.stack.append(tag)
    def handle_endtag(self,tag): require(bool(self.stack) and self.stack.pop()==tag,'Unbalanced HTML')
    def handle_startendtag(self,tag,attrs): raise ValueError('Self-closing tag')
    def handle_entityref(self,name): require(name in ('amp','lt','gt','quot'),'Unsupported entity')
    def handle_comment(self,data): raise ValueError('Unexpected HTML comment')


def validate_caption(text):
    require(isinstance(text,str) and len(text.encode('utf-16-le'))//2<=CAPTION_LIMIT,'Caption exceeds Telegram limit')
    p=_CaptionParser(); p.feed(text); p.close(); require(not p.stack,'Unclosed HTML')
    return text


def russian_notes(tag,notes, *, short=False):
    stable_tag(tag)
    require(isinstance(notes,str) and notes.splitlines() and notes.splitlines()[0].strip()==f'# MonetBox {tag}','Release notes version mismatch')
    found=RU.findall(notes); require(len(found)==1,'Exact Russian release notes section required')
    lines=[]
    for raw in found[0].splitlines():
        line=raw.strip()
        if line.startswith(('- ','* ','• ')):
            item=line[2:]
            if short:
                # Preserve the topic and the first complete source sentence. Never cut HTML.
                m=re.match(r'(\*\*[^*]+\*\*\s*)(.*)',item)
                heading,body=(m[1],m[2]) if m else ('',item)
                # A line without a sentence ending remains whole for the bounded fallback.
                head_sentence=re.split(r'(?<=[.!?…])\s+(?=[А-ЯЁA-Z])',body,maxsplit=1)[0]
                item=heading+head_sentence
            lines.append('• '+inline(item))
        elif line.startswith('### '): lines.append('<b>'+escape(line[4:])+'</b>')
        elif line: lines.append(inline(line))
    require(bool(lines),'Russian changes are empty')
    return lines


def photo_caption(tag,notes):
    title=f'<b>MonetBox {stable_tag(tag)}</b> · <code>Stable</code>\n\n<b>Что нового</b>\n'
    footer=(f'\n\n<a href="{release_url(tag)}">Полный список изменений и все архитектуры</a>\n'
            'Универсальный APK следующим сообщением.\n\n#monetbox #stable')
    def compose(lines): return title+'<blockquote expandable>'+'\n'.join(lines)+'</blockquote>'+footer
    full=russian_notes(tag,notes)
    try: return validate_caption(compose(full))
    except ValueError: pass
    marker='• <i>…полный список изменений на GitHub</i>'
    summaries=russian_notes(tag,notes,short=True)
    try: return validate_caption(compose([*summaries,marker]))
    except ValueError: pass
    selected=[]
    for line in summaries:
        try: validate_caption(compose([*selected,line,marker]))
        except ValueError: break
        selected.append(line)
    return validate_caption(compose([*selected,marker]))


def apk_caption(tag,size,digest):
    require(type(size) is int and 0<size<=300*1024*1024 and SHA256.fullmatch(digest),'Invalid verified APK metadata')
    return validate_caption(f'<b>MonetBox {stable_tag(tag)}</b> · <code>Stable</code>\n'
        f'<code>{telegram_apk_name(apk_name(tag))}</code>\n{size/1024/1024:.1f} МБ · Android 7.0+\n'
        'Универсальная сборка · arm64-v8a, armeabi-v7a, x86_64\n\n'
        f'SHA-256: <code>{digest}</code>\n\n#monetbox #apk #stable')


def buttons(tag):
    stable_tag(tag)
    return [[{'text':'GitHub Release','url':release_url(tag)},
             {'text':'ARM64 APK','url':asset_url(tag,apk_name(tag,'arm64-v8a'))}],
            [{'text':'Исходный код','url':REPO}]]


def verify_release(tag,commit,release,ref,folder):
    stable_tag(tag); folder=Path(folder)
    require(isinstance(commit,str) and SHA1.fullmatch(commit),'Invalid dispatch commit')
    require(ref.get('ref')==f'refs/tags/{tag}' and ref.get('object',{}).get('type')=='commit' and ref.get('object',{}).get('sha')==commit,
            'Tag is not the exact dispatch commit')
    require(type(release.get('id')) is int and release['id']>0 and release.get('tag_name')==tag and release.get('target_commitish')==commit and release.get('draft') is False and release.get('prerelease') is False and release.get('html_url')==release_url(tag) and bool(release.get('published_at')),'Release is not the exact published Stable release')
    russian_notes(tag,release.get('body'))
    assets=release.get('assets'); require(isinstance(assets,list),'Release assets missing')
    by_name={a.get('name'):a for a in assets}
    expected={apk_name(tag,v) for v in VARIANTS}|{'checksums.txt'}
    require(len(assets)==5 and set(by_name)==expected,'Unexpected release assets')
    for name in expected:
        a=by_name[name]; limit=65536 if name=='checksums.txt' else 300*1024*1024
        require(a.get('state')=='uploaded' and type(a.get('size')) is int and 0<a['size']<=limit and isinstance(a.get('digest'),str) and re.fullmatch(r'sha256:[a-f0-9]{64}',a['digest']) and a.get('browser_download_url')==asset_url(tag,name),'Release asset metadata mismatch')
    checksum_path=folder/'checksums.txt'; meta=by_name['checksums.txt']
    require(checksum_path.is_file() and checksum_path.stat().st_size==meta['size'] and 'sha256:'+file_sha(checksum_path)==meta['digest'],'Checksum asset integrity mismatch')
    entries={}
    for line in checksum_path.read_text(encoding='ascii').splitlines():
        m=re.fullmatch(r'([a-f0-9]{64})  (LxBox-[A-Za-z0-9_.-]+\.apk)',line); require(m is not None and m[2] not in entries,'Invalid checksum manifest'); entries[m[2]]=m[1]
    require(set(entries)==expected-{'checksums.txt'} and all('sha256:'+d==by_name[n]['digest'] for n,d in entries.items()),'Release checksum manifest mismatch')
    name=apk_name(tag); apk=folder/name; d=entries[name]
    require(apk.is_file() and apk.stat().st_size==by_name[name]['size'] and file_sha(apk)==d,'Universal APK integrity mismatch')
    return apk,d


class TelegramBot:
    READ_METHODS = frozenset(('getMe', 'getChat', 'getChatMember'))
    TRANSIENT_STATUS = frozenset((408, 429, 500, 502, 503, 504))
    MAX_READ_ATTEMPTS = 3
    MAX_RETRY_WAIT = 20

    def __init__(self, token):
        import requests
        self.session = requests.Session()
        self.endpoint = 'https://api.telegram.org/bot' + token + '/'
        self._retryable_errors = (requests.exceptions.ConnectionError, requests.exceptions.Timeout)
        self._tls_errors = (requests.exceptions.SSLError,)

    def call(self, method, *, data=None, files=None):
        # Only read-only preflight calls can retry. Never follow redirects or
        # print request URLs, response bodies, or original exceptions.
        if method not in self.READ_METHODS | {'sendPhoto'}:
            raise DeliveryError('Unsupported Telegram operation')
        is_read = method in self.READ_METHODS
        attempts = self.MAX_READ_ATTEMPTS if is_read else 1
        for attempt in range(attempts):
            delay = 2 ** attempt
            try:
                response = self.session.post(
                    self.endpoint + method, data=data, files=files,
                    timeout=(15, 30 if is_read else 120), allow_redirects=False,
                )
            except Exception as error:
                if attempt + 1 < attempts and isinstance(error, self._retryable_errors) and not isinstance(error, self._tls_errors):
                    time.sleep(delay)
                    continue
                raise DeliveryError(f'Telegram {method} returned an uncertain error') from None
            try:
                payload = response.json()
            except Exception:
                payload = None
            status = response.status_code
            if (status == 200 and isinstance(payload, dict) and payload.get('ok') is True
                    and isinstance(payload.get('result'), dict)):
                return payload['result']
            code = payload.get('error_code') if status == 200 and isinstance(payload, dict) and payload.get('ok') is False else status
            if type(code) is int and code in self.TRANSIENT_STATUS and attempt + 1 < attempts:
                if code == 429:
                    params = payload.get('parameters') if isinstance(payload, dict) else None
                    wait = params.get('retry_after') if isinstance(params, dict) else None
                    if type(wait) is not int or not 0 <= wait <= self.MAX_RETRY_WAIT:
                        raise DeliveryError(f'Telegram {method} rate limited; stop preflight') from None
                    delay = max(delay, wait)
                time.sleep(delay)
                continue
            if not is_read:
                raise DeliveryError('Photo acknowledgement not verified; inspect channel before recovery')
            raise DeliveryError(f'Telegram {method} failed preflight')

    def resolve(self):
        bot = self.call('getMe')
        require(positive(bot.get('id')) and bot.get('is_bot') is True, 'Telegram bot identity not verified')
        chat = self.call('getChat', data={'chat_id': CHAT})
        require(chat.get('type') == 'channel' and isinstance(chat.get('username'), str)
                and chat['username'].lower() == CHAT[1:].lower()
                and type(chat.get('id')) is int and chat['id'] < 0,
                'Production channel identity not verified')
        member = self.call('getChatMember', data={'chat_id': chat['id'], 'user_id': bot['id']})
        user = member.get('user')
        require(isinstance(user, dict) and type(user.get('id')) is int and user['id'] == bot['id'],
                'Telegram channel membership identity not verified')
        require(member.get('status') == 'creator' or member.get('status') == 'administrator' and member.get('can_post_messages') is True,
                'Bot lacks channel posting permission')
        self.bot_id = bot['id']
        self.chat_id = chat['id']
        return self.chat_id

    def send_photo(self, banner, caption, keyboard):
        with Path(banner).open('rb') as photo:
            result = self.call('sendPhoto', data={
                'chat_id': self.chat_id, 'caption': caption, 'parse_mode': 'HTML',
                'disable_notification': 'false',
                'reply_markup': json.dumps({'inline_keyboard': keyboard}),
            }, files={'photo': photo})
        chat = result.get('chat')
        if not (positive(result.get('message_id')) and isinstance(chat, dict)
                and chat.get('id') == self.chat_id
                and isinstance(result.get('photo'), list) and result['photo']):
            raise DeliveryError('Photo acknowledgement not verified; inspect channel before recovery')
        return result['message_id']


async def deliver(bot, client, peer, banner, apk, digest, caption, file_caption, keyboard, *, receipt, get_peer_id):
    # Upload first without publishing so failed uploads cannot leave an orphan
    # banner. The checkpoint must be stored before each message operation.
    state = receipt.state
    apk = Path(apk)
    size = apk.stat().st_size
    if (state['stage'] != 'not_sent' or not receipt.matches_peer(bot.chat_id)
            or state['apk_name'] != apk.name or state['sha256'] != digest or state['size_bytes'] != size):
        raise DeliveryError('Verified APK or destination differs from delivery receipt')
    require(file_sha(apk) == digest, 'APK changed before upload')
    name = telegram_apk_name(apk.name)
    try:
        uploaded = await client.upload_file(str(apk), file_name=name, file_size=size)
    except Exception:
        raise DeliveryError('APK upload failed before any message publication') from None
    if uploaded is None:
        raise DeliveryError('APK upload not acknowledged before publication')
    require(apk.stat().st_size == size and file_sha(apk) == digest, 'APK changed during upload')
    receipt.mark('banner_pending')
    try:
        banner_id = bot.send_photo(banner, caption, keyboard)
    except Exception:
        raise DeliveryError('Photo delivery uncertain; inspect channel before recovery') from None
    if not positive(banner_id):
        raise DeliveryError('Photo acknowledgement not verified; inspect channel before recovery')
    receipt.mark('banner_confirmed', banner_id=banner_id)
    receipt.mark('apk_pending')
    try:
        message = await client.send_file(
            peer, uploaded, caption=file_caption, parse_mode='html',
            force_document=True, silent=True, mime_type='application/vnd.android.package-archive',
        )
        apk_id = getattr(message, 'id', None)
        document = getattr(message, 'document', None)
        file = getattr(message, 'file', None)
        confirmed = (
            positive(apk_id) and apk_id != banner_id
            and get_peer_id(message.peer_id) == bot.chat_id
            and getattr(document, 'size', None) == size
            and getattr(file, 'name', None) == name
        )
    except Exception:
        raise DeliveryError('Banner may be posted; APK delivery uncertain. Do not retry the whole announcement.') from None
    if not confirmed:
        raise DeliveryError('APK acknowledgement not verified; inspect channel before recovery')
    receipt.mark('complete', apk_id=apk_id)
    return banner_id, apk_id


async def publish(banner, apk, digest, caption, file_caption, keyboard, *, receipt):
    from telethon import TelegramClient, utils
    from telethon.sessions import MemorySession
    import cryptg  # Fail before any publication if the pinned accelerated transport is unavailable.
    token = os.environ.get('TG_BOT_TOKEN', '')
    api_id = os.environ.get('TG_API_ID', '')
    api_hash = os.environ.get('TG_API_HASH', '')
    require(bool(token and api_id.isdecimal() and api_hash), 'Telegram credentials missing')
    bot = TelegramBot(token)
    client = None
    try:
        chat_id = bot.resolve()
        client = TelegramClient(
            MemorySession(), int(api_id), api_hash, request_retries=0,
            connection_retries=0, auto_reconnect=False, flood_sleep_threshold=0,
        )
        await client.start(bot_token=token)
        identity = await client.get_me()
        require(getattr(identity, 'bot', None) is True and getattr(identity, 'id', None) == bot.bot_id,
                'MTProto bot differs from verified bot')
        peer = await client.get_input_entity(CHAT)
        require(utils.get_peer_id(peer) == chat_id, 'MTProto destination differs from verified channel')
        receipt.bind_peer(chat_id)
        return await deliver(bot, client, peer, banner, apk, digest, caption, file_caption, keyboard,
                             receipt=receipt, get_peer_id=utils.get_peer_id)
    finally:
        # Cleanup failure does not invalidate already confirmed messages.
        if client is not None:
            with suppress(Exception):
                await client.disconnect()
        with suppress(Exception):
            bot.session.close()


HOLIDAY_ART = frozenset(('new-year', 'christmas', 'lunar-new-year', 'valentine',
                         'spring', 'easter', 'april-fools', 'halloween'))
ART_DIRS = (ROOT/'scripts/telegram_release/resonance_art',
            ROOT/'scripts/telegram_release/resonance_holiday_art')


def _verify_rendered_banner(path):
    from PIL import Image
    if not path.is_file() or path.is_symlink() or not 0 < path.stat().st_size <= 8 * 1024**2:
        raise ValueError('Artwork render missing or oversized')
    with Image.open(path) as image:
        if image.format != 'PNG' or image.size != SIZE or image.mode != 'RGB':
            raise ValueError('Artwork render does not match the required PNG canvas')
        image.verify()
    with Image.open(path) as image:
        image.load()


def render_release_banner(tag, output, selection):
    """Render the immutable selected artwork, or the unchanged original card.

    The shared renderer verifies manifest metadata and source bytes. We verify
    the resulting PNG, then atomically move it into the requested output slot.
    Artwork is optional: no failed candidate can block the verified release or
    replace it with a partial/non-PNG render. Never try another rotation index.
    """
    output = Path(output)
    _protect_artwork_output(output)
    if selection.theme == 'standard':
        if selection.fallback:
            print('::warning title=Release artwork::Optional artwork history or publication date unavailable; original banner retained.')
        generate_banner(tag, output)
        return 'standard'
    try:
        # Keep the optional renderer import inside the fallback boundary. The
        # default stock banner remains available even if artwork isn't checked out.
        from resonance_banner import generate_resonance_banner, generate_resonance_holiday_banner
        if selection.theme == 'rotation':
            if type(selection.index) is not int or not 0 <= selection.index < 21:
                raise ValueError('Invalid rotation index')
        elif selection.theme not in HOLIDAY_ART or selection.index is not None:
            raise ValueError('Invalid holiday artwork key')
        output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='.monetbox-art-', dir=output.parent) as temp:
            candidate = Path(temp)/'candidate.png'
            if selection.theme == 'rotation':
                generate_resonance_banner(tag, candidate, selection.index, fallback_to_default=False)
            else:
                generate_resonance_holiday_banner(tag, candidate, selection.theme, fallback_to_default=False)
            _verify_rendered_banner(candidate)
            os.replace(candidate, output)
        if selection.theme == 'rotation':
            round_no, position = selection.key
            print(f'Artwork: round {round_no}, position {position}.')
        else:
            print(f'Artwork: {selection.theme}.')
        return selection.theme
    except Exception:
        # Never include paths/raw decoder or renderer text. Preserve the ordinal
        # and calendar plan; do not skip to another design after a failure.
        print('::warning title=Release artwork::Selected artwork unavailable or invalid; original banner retained.')
    generate_banner(tag, output)
    return 'standard'


def _protect_artwork_output(path):
    # Dry-run files and receipts are outputs, never a way to rewrite approved
    # source artwork or the app's original branding assets.
    resolved = path.resolve()
    protected = [ROOT/'app/assets/fonts/Onest-Bold.ttf', ROOT/'app/assets/fonts/Onest-Medium.ttf',
                 ROOT/'app/assets/icons/app_icon.png']
    for directory in ART_DIRS:
        if resolved.is_relative_to(directory.resolve()):
            raise ValueError('Output path aliases a protected release file or receipt')
        if directory.is_dir():
            protected.extend(p for p in directory.iterdir() if p.is_file())
    _distinct_paths(path, protected)



def _distinct_paths(output, protected):
    # A user-specified dry-run path must never rewrite the verified input
    # bytes or an earlier delivery receipt (including local aliases).
    for path in protected:
        if output.resolve() == path.resolve() or (
                output.exists() and path.exists() and output.samefile(path)):
            raise ValueError('Output path aliases a protected release file or receipt')



def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tag',required=True); parser.add_argument('--commit',required=True)
    parser.add_argument('--release-json',type=Path,required=True); parser.add_argument('--tag-ref-json',type=Path,required=True)
    parser.add_argument('--assets-dir',type=Path,required=True); parser.add_argument('--banner',type=Path,required=True)
    parser.add_argument('--receipt',type=Path)
    parser.add_argument('--release-history',type=Path,help='Optional public release metadata for artwork selection')
    parser.add_argument('--dry-run',action='store_true')
    args=parser.parse_args(argv)
    try:
        release=json.loads(args.release_json.read_text()); ref=json.loads(args.tag_ref_json.read_text())
        apk,digest=verify_release(args.tag,args.commit,release,ref,args.assets_dir)
        photo=photo_caption(args.tag,release['body']); file=apk_caption(args.tag,apk.stat().st_size,digest); keyboard=buttons(args.tag)
        inputs = [args.release_json, args.tag_ref_json, args.assets_dir/'checksums.txt']
        inputs.extend(args.assets_dir/apk_name(args.tag, variant) for variant in VARIANTS)
        if args.release_history is not None:
            inputs.append(args.release_history)
        if args.receipt is not None:
            _distinct_paths(args.receipt, [*inputs, args.banner])
        _distinct_paths(args.banner, [*inputs, *([args.receipt] if args.receipt is not None else [])])
        if args.receipt is not None:
            _protect_artwork_output(args.receipt)
        selection = select_artwork(release, args.release_history)
        render_release_banner(args.tag, args.banner, selection)
        if args.dry_run:
            print('DRY RUN — no Telegram requests\n\n'+photo+'\n\n'+file); return 0
        # No Telegram transport without an enabled exact first-attempt dispatch.
        run_id = os.environ.get('GITHUB_RUN_ID', '')
        require(
            os.environ.get('GITHUB_REPOSITORY') == 'quiitar/MonetBox'
            and os.environ.get('GITHUB_REF') == 'refs/heads/main'
            and os.environ.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
            and os.environ.get('GITHUB_SHA') == args.commit
            and os.environ.get('RUN_MODE') == 'stable-release'
            and os.environ.get('GITHUB_RUN_ATTEMPT') == '1'
            and os.environ.get('SKIP_TELEGRAM') == 'false'
            and re.fullmatch(r'[1-9][0-9]{0,20}', run_id),
            'Live publication is limited to an enabled first-run Stable dispatch',
        )
        require(args.receipt is not None, 'Live publication requires an unused receipt path')
        receipt = DeliveryReceipt.create(
            args.receipt, tag=args.tag, commit=args.commit, release_id=release['id'],
            apk=apk, digest=digest, run_id=int(run_id), run_attempt=1,
        )
        previous_logging = logging.root.manager.disable
        try:
            logging.disable(logging.CRITICAL)
            ids = asyncio.run(publish(args.banner, apk, digest, photo, file, keyboard, receipt=receipt))
        finally:
            logging.disable(previous_logging)
        if receipt.state['stage'] != 'complete' or ids != (receipt.state['banner_id'], receipt.state['apk_id']):
            raise DeliveryError('Delivery completion was not confirmed')
        print('MonetBox Stable: banner and universal APK confirmed in the configured public channel.')
        return 0
    except Exception as e:
        # Only safe fixed diagnostics; never expose tokens or API response text.
        print('MonetBox Telegram poster failed; inspect delivery before any manual retry.', file=sys.stderr)
        if isinstance(e, DeliveryError) or isinstance(e, ValueError) and str(e) in (
            'Telegram credentials missing', 'Bot lacks channel posting permission',
            'Telegram bot identity not verified', 'Telegram channel membership identity not verified',
            'Production channel identity not verified', 'MTProto bot differs from verified bot',
            'MTProto destination differs from verified channel',
            'Live publication is limited to an enabled first-run Stable dispatch',
            'Live publication requires an unused receipt path',
            'APK changed before upload', 'APK changed during upload',
            'Output path aliases a protected release file or receipt',
        ):
            print(str(e), file=sys.stderr)
        return 1

if __name__=='__main__': raise SystemExit(main())

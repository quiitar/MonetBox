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
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

from banner import generate_banner, ROOT, TAG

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
    def __init__(self,token):
        import requests
        self.session=requests.Session(); self.endpoint='https://api.telegram.org/bot'+token+'/'
    def call(self,method,*,data=None,files=None):
        # Never print request URLs, response bodies, or exception messages: bot token is in URL.
        try:
            response=self.session.post(self.endpoint+method,data=data,files=files,timeout=(15,120))
            result=response.json()
        except Exception: raise RuntimeError(f'Telegram {method} returned an uncertain error') from None
        if response.status_code!=200 or result.get('ok') is not True: raise RuntimeError(f'Telegram {method} rejected request')
        return result['result']
    def resolve(self):
        bot=self.call('getMe'); chat=self.call('getChat',data={'chat_id':CHAT})
        require(chat.get('type')=='channel' and str(chat.get('username','')).lower()==CHAT[1:].lower() and type(chat.get('id')) is int,'Production channel identity not verified')
        member=self.call('getChatMember',data={'chat_id':chat['id'],'user_id':bot['id']})
        require(member.get('status')=='creator' or member.get('status')=='administrator' and member.get('can_post_messages') is True,'Bot lacks channel posting permission')
        self.chat_id=chat['id']
        return self.chat_id
    def send_photo(self,banner,caption,keyboard):
        with Path(banner).open('rb') as photo:
            result=self.call('sendPhoto',data={'chat_id':self.chat_id,'caption':caption,'parse_mode':'HTML','reply_markup':json.dumps({'inline_keyboard':keyboard})},files={'photo':photo})
        require(type(result.get('message_id')) is int and result['message_id']>0 and result.get('chat',{}).get('id')==self.chat_id,'Photo send acknowledgement missing')
        return result['message_id']


async def deliver(bot,client,peer,banner,apk,digest,caption,file_caption,keyboard):
    # Upload first without publishing so a failed (large) upload cannot leave an orphan banner.
    require(file_sha(apk)==digest,'APK changed before upload')
    uploaded=await client.upload_file(str(apk),file_name=telegram_apk_name(Path(apk).name))
    require(file_sha(apk)==digest,'APK changed during upload')
    bot.send_photo(banner,caption,keyboard)
    try:
        await client.send_file(peer,uploaded,caption=file_caption,parse_mode='html',force_document=True,silent=True)
    except Exception: raise RuntimeError('Banner may be posted; APK delivery uncertain. Do not retry the whole announcement.') from None


async def publish(banner,apk,digest,caption,file_caption,keyboard):
    from telethon import TelegramClient, utils
    from telethon.sessions import MemorySession
    import cryptg  # Fail before any publication if the pinned accelerated transport is unavailable.
    token=os.environ.get('TG_BOT_TOKEN',''); api_id=os.environ.get('TG_API_ID',''); api_hash=os.environ.get('TG_API_HASH','')
    require(bool(token and api_id.isdecimal() and api_hash),'Telegram credentials missing')
    bot=TelegramBot(token)
    chat_id=bot.resolve()
    client=TelegramClient(MemorySession(),int(api_id),api_hash,request_retries=0,connection_retries=0,auto_reconnect=False,flood_sleep_threshold=0)
    try:
        await client.start(bot_token=token)
        peer=await client.get_input_entity(CHAT)
        require(utils.get_peer_id(peer)==chat_id,'MTProto destination differs from verified channel')
        await deliver(bot,client,peer,banner,apk,digest,caption,file_caption,keyboard)
    finally: await client.disconnect()


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tag',required=True); parser.add_argument('--commit',required=True)
    parser.add_argument('--release-json',type=Path,required=True); parser.add_argument('--tag-ref-json',type=Path,required=True)
    parser.add_argument('--assets-dir',type=Path,required=True); parser.add_argument('--banner',type=Path,required=True)
    parser.add_argument('--dry-run',action='store_true')
    args=parser.parse_args(argv)
    try:
        release=json.loads(args.release_json.read_text()); ref=json.loads(args.tag_ref_json.read_text())
        apk,digest=verify_release(args.tag,args.commit,release,ref,args.assets_dir)
        photo=photo_caption(args.tag,release['body']); file=apk_caption(args.tag,apk.stat().st_size,digest); keyboard=buttons(args.tag)
        generate_banner(args.tag,args.banner)
        if args.dry_run:
            print('DRY RUN — no Telegram requests\n\n'+photo+'\n\n'+file); return 0
        # When not configured, do not attempt any network request to Telegram.
        require(os.environ.get('GITHUB_REPOSITORY')=='quiitar/MonetBox' and os.environ.get('GITHUB_REF')=='refs/heads/main' and os.environ.get('RUN_MODE')=='stable-release' and os.environ.get('GITHUB_RUN_ATTEMPT')=='1' and os.environ.get('SKIP_TELEGRAM')=='false','Live publication is limited to an enabled first-run Stable dispatch')
        logging.disable(logging.CRITICAL)
        asyncio.run(publish(args.banner,apk,digest,photo,file,keyboard))
        print('MonetBox Stable: banner and universal APK sent to the configured public channel.'); return 0
    except Exception as e:
        # Only known local validation messages; never expose tokens or API response text.
        print('MonetBox Telegram poster failed; inspect delivery before any manual retry.',file=sys.stderr)
        if isinstance(e, (ValueError,RuntimeError)) and str(e) in ('Telegram credentials missing','Bot lacks channel posting permission','Production channel identity not verified','Banner may be posted; APK delivery uncertain. Do not retry the whole announcement.'):
            print(str(e),file=sys.stderr)
        return 1

if __name__=='__main__': raise SystemExit(main())

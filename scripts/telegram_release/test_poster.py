"""Offline release poster and stable-only guards. Never contacts GitHub/Telegram."""
import asyncio
import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock, patch

import poster

TAG = 'v2.27.4'
SHA = 'a' * 40
REPO = 'https://github.com/quiitar/MonetBox'
URL = REPO + '/releases/tag/' + TAG
NOTES = '# MonetBox v2.27.4\n\n<details open>\n<summary>English</summary>\n- English only.\n</details>\n<details open>\n<summary>Русский</summary>\n- **Сигнал.** Цвет & <контур>. `code` [Документация](https://example.test/a?x=1&y=2)\n- Исправления стабильности.\n</details>\n<details open>\n<summary>简体中文</summary>\n- 中文\n</details>\n'


def fixture(folder):
    assets = []
    sums = []
    for variant in poster.VARIANTS:
        name = f'LxBox-{TAG}-{variant}.apk'
        data = ('APK fixture ' + variant).encode()
        digest = hashlib.sha256(data).hexdigest()
        assets.append(dict(name=name, state='uploaded', size=len(data), digest='sha256:'+digest,
                           browser_download_url=REPO+'/releases/download/'+TAG+'/'+name))
        sums.append(digest+'  '+name+'\n')
        if variant == 'universal': (folder/name).write_bytes(data)
    checksum = ''.join(sums).encode()
    (folder/'checksums.txt').write_bytes(checksum)
    assets.append(dict(name='checksums.txt',state='uploaded',size=len(checksum),digest='sha256:'+hashlib.sha256(checksum).hexdigest(),browser_download_url=REPO+'/releases/download/'+TAG+'/checksums.txt'))
    release = dict(id=42, name='MonetBox '+TAG, tag_name=TAG, target_commitish=SHA, draft=False, prerelease=False, html_url=URL, published_at='2026-12-29T00:00:00Z', body=NOTES, assets=assets)
    ref = dict(ref='refs/tags/'+TAG, object=dict(type='commit',sha=SHA))
    return release,ref


class PosterTest(unittest.TestCase):
    def test_caption_russian_tags_escaping_and_limit(self):
        cap=poster.photo_caption(TAG,NOTES)
        self.assertIn('#monetbox #stable', cap)
        self.assertIn('<blockquote expandable>',cap)
        self.assertIn('Цвет &amp; &lt;контур&gt;',cap)
        self.assertIn('<b>Сигнал.</b>',cap)
        self.assertIn('<code>code</code>',cap)
        self.assertNotIn('English only',cap)
        self.assertNotIn('中文',cap)
        self.assertIn(URL,cap)
        poster.validate_caption(cap)
        long=NOTES.replace('- Исправления стабильности.','\n'.join('- <очень> длинное изменение '+('русский текст '*12) for _ in range(25)))
        result=poster.photo_caption(TAG,long)
        self.assertIn('полный список',result)
        poster.validate_caption(result)
        self.assertLessEqual(len(result.encode('utf-16-le'))//2,1024)

    def test_2_27_6_stable_caption_keeps_all_nine_source_topics(self):
        tag = 'v2.27.6'
        notes = (poster.ROOT / 'docs/releases/v2.27.6.md').read_text(encoding='utf-8')
        summaries = poster.russian_notes(tag, notes, short=True)
        caption = poster.photo_caption(tag, notes)
        self.assertEqual(len(summaries), 9)
        for summary in summaries:
            self.assertIn(summary, caption)
        self.assertIn('полный список изменений на GitHub', caption)
        self.assertIn(poster.release_url(tag), caption)
        self.assertLessEqual(len(caption.encode('utf-16-le')) // 2, 1024)
        self.assertEqual(poster.validate_caption(caption), caption)

    def test_long_changelog_keeps_all_short_topic_summaries(self):
        previous = '- Исправления стабильности.'
        bullets = '\n'.join(f'- **Тема {i}.** Короткое описание. ' + 'Длинное дополнительное объяснение. '*30 for i in range(1,5))
        notes = NOTES.replace(previous, bullets)
        caption = poster.photo_caption(TAG,notes)
        for i in range(1,5): self.assertIn(f'<b>Тема {i}.</b>',caption)
        self.assertIn('полный список',poster.validate_caption(caption))

    def test_stable_and_exact_notes_only(self):
        for tag in ('v2.27.4-rc.2','v2.027.4','v2.27.4-beta','../v2.27.4'):
            with self.assertRaises(ValueError): poster.photo_caption(tag,NOTES)
        for notes in (NOTES.replace('v2.27.4','v2.27.3'), NOTES.replace('Русский','Other')):
            with self.assertRaises(ValueError): poster.photo_caption(TAG,notes)

    def test_apk_caption_and_buttons(self):
        cap=poster.apk_caption(TAG,100,'b'*64)
        self.assertIn('#monetbox #apk #stable',cap)
        self.assertIn('Android 7.0+',cap)
        self.assertIn('<code>MonetBox-'+TAG+'-universal.apk</code>',cap)
        self.assertNotIn('LxBox-',cap)
        self.assertEqual(poster.apk_name(TAG),'LxBox-'+TAG+'-universal.apk')
        self.assertIn('b'*64,cap)
        poster.validate_caption(cap)
        self.assertIn(REPO+'/releases/download/'+TAG+'/LxBox-'+TAG+'-arm64-v8a.apk',str(poster.buttons(TAG)))
        with self.assertRaises(ValueError): poster.apk_caption(TAG,100,'bad')

    def test_release_and_checksums_are_pinned(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d); release,ref=fixture(folder)
            apk,digest=poster.verify_release(TAG,SHA,release,ref,folder)
            self.assertEqual(apk.name,'LxBox-'+TAG+'-universal.apk')
            self.assertEqual(hashlib.sha256(apk.read_bytes()).hexdigest(),digest)
            for k,v in [('draft',True),('prerelease',True),('target_commitish','b'*40),('html_url','https://example.test'),('body',NOTES.replace(TAG,'v2.27.3'))]:
                with self.subTest(k=k), self.assertRaises(ValueError): poster.verify_release(TAG,SHA,{**release,k:v},ref,folder)
            with self.assertRaises(ValueError): poster.verify_release(TAG,SHA,release,{**ref,'object':{'type':'commit','sha':'c'*40}},folder)
            with self.assertRaises(ValueError): poster.verify_release(TAG,SHA,{**release,'assets':release['assets'][:-1]},ref,folder)
            apk.write_bytes(b'changed')
            with self.assertRaises(ValueError): poster.verify_release(TAG,SHA,release,ref,folder)

    def test_banner_uses_real_brand_assets(self):
        try: from PIL import Image
        except ImportError: self.skipTest('Pillow available in render environment')
        with tempfile.TemporaryDirectory() as d:
            output=Path(d)/'banner.png'
            poster.generate_banner(TAG,output)
            with Image.open(output) as image:
                self.assertEqual(image.format,'PNG'); self.assertEqual(image.size,(1200,630)); self.assertEqual(image.mode,'RGB')

    def test_delivery_order_and_silent_apk(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d); release,ref=fixture(folder); apk,digest=poster.verify_release(TAG,SHA,release,ref,folder)
            banner=folder/'banner.png'; banner.write_bytes(b'fixture')
            seen=[]
            def new_receipt(name):
                receipt=poster.DeliveryReceipt.create(folder/name,tag=TAG,commit=SHA,release_id=release['id'],apk=apk,digest=digest,run_id=123,run_attempt=1)
                receipt.bind_peer(-1001)
                return receipt
            async def upload(path,*,file_name,file_size):
                seen.append('upload')
                self.assertEqual(Path(path),apk)
                self.assertEqual(Path(path).name,'LxBox-'+TAG+'-universal.apk')
                self.assertEqual(file_name,'MonetBox-'+TAG+'-universal.apk')
                self.assertEqual(file_size,apk.stat().st_size)
                self.assertEqual(poster.file_sha(path),digest)
                return object()
            async def send(*args,**kwargs):
                seen.append('apk')
                self.assertTrue(kwargs['silent'])
                self.assertEqual(kwargs['parse_mode'],'html')
                self.assertTrue(kwargs['force_document'])
                return SimpleNamespace(id=12, peer_id=-1001,
                    document=SimpleNamespace(size=apk.stat().st_size),
                    file=SimpleNamespace(name='MonetBox-'+TAG+'-universal.apk'))
            def photo(*args):
                seen.append('photo')
                return 11
            bot=Mock(chat_id=-1001); bot.send_photo.side_effect=photo
            client=Mock(); client.upload_file=AsyncMock(side_effect=upload); client.send_file=AsyncMock(side_effect=send)
            receipt=new_receipt('receipt.json')
            ids=asyncio.run(poster.deliver(bot,client,'peer',banner,apk,digest,poster.photo_caption(TAG,NOTES),poster.apk_caption(TAG,apk.stat().st_size,digest),poster.buttons(TAG),receipt=receipt,get_peer_id=lambda x:x))
            self.assertEqual(ids,(11,12))
            self.assertEqual(receipt.state['stage'],'complete')
            self.assertEqual(seen,['upload','photo','apk'])
            self.assertEqual(poster.file_sha(apk),digest)
            self.assertTrue(apk.is_file())
            self.assertFalse((folder/('MonetBox-'+TAG+'-universal.apk')).exists())
            seen.clear(); bot.send_photo.side_effect=RuntimeError('test transport error')
            receipt=new_receipt('receipt2.json')
            with self.assertRaises(RuntimeError): asyncio.run(poster.deliver(bot,client,'peer',banner,apk,digest,'caption','file',[],receipt=receipt,get_peer_id=lambda x:x))
            self.assertEqual(seen,['upload'])
            self.assertEqual(receipt.state['stage'],'banner_pending')

    def test_production_channel_permission(self):
        user={'id':7,'is_bot':True}
        channel={'id':-1001,'type':'channel','username':'hackrealese'}
        member={'status':'administrator','can_post_messages':True,'user':{'id':7}}
        bot=poster.TelegramBot.__new__(poster.TelegramBot); bot.call=Mock(side_effect=[user,channel,member])
        self.assertEqual(bot.resolve(),-1001)
        bot.call=Mock(side_effect=[user,{**channel,'username':'test-channel'}])
        with self.assertRaises(ValueError): bot.resolve()
        bot.call=Mock(side_effect=[user,channel,{**member,'can_post_messages':False}])
        with self.assertRaises(ValueError): bot.resolve()

    def test_caption_validator_rejects_bad_tags_and_limits(self):
        for caption in ('<b>bad', '<script>x</script>', '<a href="javascript:bad">x</a>', '🧡'*513):
            with self.subTest(caption=caption[:15]), self.assertRaises(ValueError): poster.validate_caption(caption)

    def test_release_can_explicitly_skip_telegram(self):
        text=(poster.ROOT/'.github/workflows/ci.yml').read_text()
        inputs=text.split('  workflow_dispatch:',1)[1].split('permissions:',1)[0]
        self.assertIn('      skip_telegram:',inputs)
        self.assertIn('type: boolean',inputs.split('      skip_telegram:',1)[1].split('      abi:',1)[0])
        section=text.split('  telegram-release:',1)[1]
        self.assertIn("github.event.inputs.skip_telegram == 'false'",section)
        self.assertIn("SKIP_TELEGRAM: ${{ github.event.inputs.skip_telegram }}",section)

    def test_live_poster_requires_explicit_telegram_enabled(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d); release,ref=fixture(folder)
            (folder/'release.json').write_text(json.dumps(release))
            (folder/'ref.json').write_text(json.dumps(ref))
            args=['--tag',TAG,'--commit',SHA,'--release-json',str(folder/'release.json'),
                  '--tag-ref-json',str(folder/'ref.json'),'--assets-dir',str(folder),'--banner',str(folder/'banner.png'),
                  '--receipt',str(folder/'receipt.json')]
            base={'GITHUB_REPOSITORY':'quiitar/MonetBox','GITHUB_REF':'refs/heads/main',
                  'RUN_MODE':'stable-release','GITHUB_RUN_ATTEMPT':'1','GITHUB_EVENT_NAME':'workflow_dispatch',
                  'GITHUB_SHA':SHA,'GITHUB_RUN_ID':'123'}
            for choice in ('true','', 'unknown'):
                with self.subTest(choice=choice), patch.dict('os.environ',{**base,'SKIP_TELEGRAM':choice},clear=True), \
                    patch.object(poster,'generate_banner'), patch.object(poster,'publish',new_callable=AsyncMock) as send:
                    self.assertNotEqual(poster.main(args),0)
                    send.assert_not_awaited()
            with patch.dict('os.environ',{**base,'SKIP_TELEGRAM':'false'},clear=True), \
                patch.object(poster,'generate_banner'), patch.object(poster,'publish',new_callable=AsyncMock) as send:
                async def confirm(*args, receipt):
                    receipt.bind_peer(-1001)
                    receipt.mark('banner_pending')
                    receipt.mark('banner_confirmed',banner_id=11)
                    receipt.mark('apk_pending')
                    receipt.mark('complete',apk_id=12)
                    return 11,12
                send.side_effect=confirm
                self.assertEqual(poster.main(args),0)
                send.assert_awaited_once()

    def test_workflow_stable_only(self):
        text=(poster.ROOT/'.github/workflows/ci.yml').read_text()
        section=text.split('  telegram-release:',1)[1]
        for phrase in ("github.repository == 'quiitar/MonetBox'", "github.ref == 'refs/heads/main'", "github.event.inputs.run_mode == 'stable-release'", "needs.meta.outputs.is_prerelease != 'true'", "needs.publish-manifest.result == 'success'", "needs.release.result == 'success'", 'github.run_attempt == 1', '@hackrealese'):
            self.assertIn(phrase,section)
        self.assertIn('continue-on-error: true',section)

if __name__ == '__main__': unittest.main()

"""Offline regression fixtures for Stable publication; no real transports."""
import asyncio
import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock, patch

import poster
from test_poster import TAG, SHA, fixture

CHAT_ID = -10012345
BOT_ID = 73
PHOTO_ID = 15
APK_ID = 16


def response(status, payload):
    return SimpleNamespace(status_code=status, json=lambda: payload)


def bot_fixture(*responses):
    bot = poster.TelegramBot.__new__(poster.TelegramBot)
    bot.session = Mock()
    bot.session.post.side_effect = responses
    bot.endpoint = 'https://example.invalid/botfixture/'
    # Inject only synthetic exception classes; real requests is lazy.
    bot._retryable_errors = (ConnectionError, TimeoutError)
    bot._tls_errors = ()
    return bot


def live_args(folder, *, receipt=True):
    release, ref = fixture(folder)
    (folder / 'release.json').write_text(json.dumps(release))
    (folder / 'tag-ref.json').write_text(json.dumps(ref))
    args = [
        '--tag', TAG, '--commit', SHA,
        '--release-json', str(folder / 'release.json'),
        '--tag-ref-json', str(folder / 'tag-ref.json'),
        '--assets-dir', str(folder), '--banner', str(folder / 'banner.png'),
    ]
    if receipt:
        args += ['--receipt', str(folder / 'receipt.json')]
    return args, release, ref


LIVE_ENV = {
    'GITHUB_REPOSITORY': 'quiitar/MonetBox', 'GITHUB_REF': 'refs/heads/main',
    'RUN_MODE': 'stable-release', 'GITHUB_RUN_ATTEMPT': '1',
    'SKIP_TELEGRAM': 'false', 'GITHUB_EVENT_NAME': 'workflow_dispatch',
    'GITHUB_RUN_ID': '123', 'GITHUB_SHA': SHA,
}


class ReliabilityTest(unittest.TestCase):
    def test_read_only_request_retries_transient_failure(self):
        bot = bot_fixture(
            response(503, {'ok': False, 'error_code': 503}),
            response(200, {'ok': True, 'result': {'id': BOT_ID}}),
        )
        with patch('time.sleep') as sleep:
            try:
                got = bot.call('getMe')
            except RuntimeError:
                got = None
        self.assertEqual(got, {'id': BOT_ID})
        self.assertEqual(bot.session.post.call_count, 2)
        sleep.assert_called_once()

    def test_read_only_rate_limit_respects_bounded_wait(self):
        bot = bot_fixture(
            response(429, {'ok': False, 'error_code': 429, 'parameters': {'retry_after': 3}}),
            response(200, {'ok': True, 'result': {'id': BOT_ID}}),
        )
        with patch('time.sleep') as sleep:
            try:
                got = bot.call('getMe')
            except RuntimeError:
                got = None
        self.assertEqual(got, {'id': BOT_ID})
        self.assertGreaterEqual(sleep.call_args.args[0], 3)
        bot = bot_fixture(response(429, {'ok': False, 'parameters': {'retry_after': 90}}))
        with patch('time.sleep') as sleep, self.assertRaises(RuntimeError):
            bot.call('getMe')
        sleep.assert_not_called()
        self.assertEqual(bot.session.post.call_count, 1)

    def test_requests_never_follow_redirects_or_retry_posts(self):
        bot = bot_fixture(response(302, {'ok': False}))
        with self.assertRaises(RuntimeError):
            bot.call('getMe')
        self.assertIs(bot.session.post.call_args.kwargs.get('allow_redirects'), False)
        bot = bot_fixture(TimeoutError('synthetic sensitive text'))
        with patch('time.sleep') as sleep, self.assertRaises(RuntimeError) as err:
            bot.call('sendPhoto')
        self.assertNotIn('synthetic sensitive text', str(err.exception))
        self.assertEqual(bot.session.post.call_count, 1)
        sleep.assert_not_called()

    def test_preflight_refuses_non_bot_and_wrong_member(self):
        chat = {'id': CHAT_ID, 'type': 'channel', 'username': 'hackrealese'}
        allowed = dict(status='administrator', can_post_messages=True, user={'id': BOT_ID})
        for identity, member in [
            ({'id': BOT_ID, 'is_bot': False}, allowed),
            ({'id': BOT_ID, 'is_bot': True}, {**allowed, 'user': {'id': BOT_ID + 1}}),
        ]:
            with self.subTest(identity=identity, member=member):
                bot = poster.TelegramBot.__new__(poster.TelegramBot)
                bot.call = Mock(side_effect=[identity, chat, member])
                with self.assertRaises((ValueError, RuntimeError)):
                    bot.resolve()

    def test_unconfirmed_apk_response_is_not_success(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            release, ref = fixture(folder)
            apk, digest = poster.verify_release(TAG, SHA, release, ref, folder)
            banner = folder / 'banner.png'
            banner.write_bytes(b'fixture')
            bot = Mock(chat_id=CHAT_ID)
            bot.send_photo.return_value = PHOTO_ID
            client = Mock()
            client.upload_file = AsyncMock(return_value=object())
            client.send_file = AsyncMock(return_value=None)
            receipt = poster.DeliveryReceipt.create(
                folder/'receipt.json', tag=TAG, commit=SHA, release_id=release['id'],
                apk=apk, digest=digest, run_id=123, run_attempt=1,
            )
            receipt.bind_peer(CHAT_ID)
            with self.assertRaises(RuntimeError):
                asyncio.run(poster.deliver(bot, client, 'peer', banner, apk, digest,
                                           'caption', 'file', [], receipt=receipt, get_peer_id=lambda x: CHAT_ID))
            self.assertEqual(receipt.state['stage'], 'apk_pending')
            self.assertEqual(bot.send_photo.call_count, 1)
            self.assertEqual(client.send_file.await_count, 1)

    def test_live_requires_receipt_before_transport(self):
        with tempfile.TemporaryDirectory() as d:
            args, _, _ = live_args(Path(d), receipt=False)
            with patch.dict('os.environ', LIVE_ENV, clear=True), \
                    patch.object(poster, 'generate_banner'), \
                    patch.object(poster, 'publish', new_callable=AsyncMock) as send:
                self.assertNotEqual(poster.main(args), 0)
                send.assert_not_awaited()

    def test_receipt_exclusive_and_write_ahead_transitions(self):
        self.assertIsNotNone(getattr(poster, 'DeliveryReceipt', None))
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            release, ref = fixture(folder)
            apk, digest = poster.verify_release(TAG, SHA, release, ref, folder)
            path = folder / 'receipt.json'
            receipt = poster.DeliveryReceipt.create(
                path, tag=TAG, commit=SHA, release_id=release['id'],
                apk=apk, digest=digest, run_id=123, run_attempt=1,
            )
            self.assertEqual(json.loads(path.read_text())['stage'], 'not_sent')
            with self.assertRaises(RuntimeError):
                poster.DeliveryReceipt.create(
                    path, tag=TAG, commit=SHA, release_id=release['id'],
                    apk=apk, digest=digest, run_id=123, run_attempt=1,
                )
            receipt.bind_peer(CHAT_ID)
            receipt.mark('banner_pending')
            receipt.mark('banner_confirmed', banner_id=PHOTO_ID)
            receipt.mark('apk_pending')
            with self.assertRaises(RuntimeError):
                receipt.mark('complete', apk_id=PHOTO_ID)
            receipt.mark('complete', apk_id=APK_ID)
            state = json.loads(path.read_text())
            self.assertEqual((state['stage'], state['banner_id'], state['apk_id']),
                             ('complete', PHOTO_ID, APK_ID))
            self.assertEqual(state['sha256'], digest)
            self.assertNotIn('token', path.read_text())

    def test_publication_stage_is_written_before_each_send(self):
        self.assertIsNotNone(getattr(poster, 'DeliveryReceipt', None))
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            release, ref = fixture(folder)
            apk, digest = poster.verify_release(TAG, SHA, release, ref, folder)
            path = folder / 'receipt.json'
            receipt = poster.DeliveryReceipt.create(
                path, tag=TAG, commit=SHA, release_id=release['id'],
                apk=apk, digest=digest, run_id=123, run_attempt=1,
            )
            receipt.bind_peer(CHAT_ID)
            banner = folder / 'banner.png'
            banner.write_bytes(b'fixture')
            bot = Mock(chat_id=CHAT_ID)
            def photo(*args):
                self.assertEqual(json.loads(path.read_text())['stage'], 'banner_pending')
                return PHOTO_ID
            bot.send_photo.side_effect = photo
            client = Mock()
            client.upload_file = AsyncMock(return_value=object())
            async def fail(*args, **kwargs):
                self.assertEqual(json.loads(path.read_text())['stage'], 'apk_pending')
                raise TimeoutError('synthetic uncertain send')
            client.send_file = AsyncMock(side_effect=fail)
            with self.assertRaises(RuntimeError):
                asyncio.run(poster.deliver(
                    bot, client, 'peer', banner, apk, digest, 'caption', 'file', [],
                    receipt=receipt, get_peer_id=lambda x: CHAT_ID,
                ))
            state = json.loads(path.read_text())
            self.assertEqual((state['stage'], state['banner_id'], state['apk_id']),
                             ('apk_pending', PHOTO_ID, None))
            self.assertEqual(bot.send_photo.call_count, 1)
            self.assertEqual(client.send_file.await_count, 1)

    def test_preflight_invalid_response_and_tls_are_not_retried(self):
        class TlsError(ConnectionError): pass
        for result in (response(200, []), response(403, {'ok': False}), TlsError('fixture')):
            with self.subTest(result=type(result)):
                bot = bot_fixture(result)
                bot._tls_errors = (TlsError,)
                with patch('time.sleep') as sleep, self.assertRaises(RuntimeError):
                    bot.call('getMe')
                sleep.assert_not_called()
                self.assertEqual(bot.session.post.call_count, 1)

    def test_photo_ack_requires_correct_channel_message_and_media(self):
        with tempfile.TemporaryDirectory() as d:
            banner = Path(d)/'banner.png'
            banner.write_bytes(b'fixture')
            good = {'message_id': PHOTO_ID, 'chat': {'id': CHAT_ID}, 'photo': [{'file_id': 'fixture'}]}
            bot = poster.TelegramBot.__new__(poster.TelegramBot)
            bot.chat_id = CHAT_ID
            bot.call = Mock(return_value=good)
            self.assertEqual(bot.send_photo(banner, 'caption', []), PHOTO_ID)
            self.assertEqual(bot.call.call_args.kwargs['data']['disable_notification'], 'false')
            for invalid in ({**good, 'message_id': True}, {**good, 'chat': {'id': CHAT_ID-1}}, {**good, 'photo': []}):
                bot.call = Mock(return_value=invalid)
                with self.assertRaises(RuntimeError):
                    bot.send_photo(banner, 'caption', [])

    def test_wrong_document_ack_never_completes_receipt(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            release, ref = fixture(folder)
            apk, digest = poster.verify_release(TAG, SHA, release, ref, folder)
            banner = folder/'banner.png'
            banner.write_bytes(b'fixture')
            good = dict(id=APK_ID, peer_id=CHAT_ID, document=SimpleNamespace(size=apk.stat().st_size), file=SimpleNamespace(name=poster.telegram_apk_name(apk.name)))
            cases = [dict(id=PHOTO_ID), dict(peer_id=CHAT_ID-1),
                     dict(document=SimpleNamespace(size=1)), dict(file=SimpleNamespace(name='unexpected.apk'))]
            for i, changes in enumerate(cases):
                with self.subTest(changes=changes):
                    receipt=poster.DeliveryReceipt.create(folder/f'receipt{i}.json',tag=TAG,commit=SHA,release_id=release['id'],apk=apk,digest=digest,run_id=123,run_attempt=1)
                    receipt.bind_peer(CHAT_ID)
                    bot=Mock(chat_id=CHAT_ID)
                    bot.send_photo.return_value=PHOTO_ID
                    client=Mock()
                    client.upload_file=AsyncMock(return_value=object())
                    client.send_file=AsyncMock(return_value=SimpleNamespace(**{**good, **changes}))
                    with self.assertRaises(RuntimeError):
                        asyncio.run(poster.deliver(bot,client,'peer',banner,apk,digest,'caption','file',[],receipt=receipt,get_peer_id=lambda x:x))
                    self.assertEqual(receipt.state['stage'],'apk_pending')
                    self.assertEqual(client.send_file.await_count,1)

    def test_mtp_identity_and_destination_must_match_preflight(self):
        import sys
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            release, ref=fixture(folder)
            apk,digest=poster.verify_release(TAG,SHA,release,ref,folder)
            for i,(identity,peer) in enumerate([(SimpleNamespace(id=BOT_ID+1,bot=True),CHAT_ID),
                                                (SimpleNamespace(id=BOT_ID,bot=False),CHAT_ID),
                                                (SimpleNamespace(id=BOT_ID,bot=True),CHAT_ID-1)]):
                with self.subTest(i=i):
                    receipt=poster.DeliveryReceipt.create(folder/f'receipt{i}.json',tag=TAG,commit=SHA,release_id=release['id'],apk=apk,digest=digest,run_id=123,run_attempt=1)
                    bot=Mock(bot_id=BOT_ID,chat_id=CHAT_ID)
                    bot.resolve.return_value=CHAT_ID
                    client=Mock()
                    client.start=AsyncMock()
                    client.get_me=AsyncMock(return_value=identity)
                    client.get_input_entity=AsyncMock(return_value=peer)
                    client.disconnect=AsyncMock()
                    client.upload_file=AsyncMock()
                    fake_modules={'telethon':SimpleNamespace(TelegramClient=lambda *a,**kw:client,utils=SimpleNamespace(get_peer_id=lambda x:x)),
                                  'telethon.sessions':SimpleNamespace(MemorySession=lambda:object()),'cryptg':object()}
                    with patch.dict(sys.modules,fake_modules), patch.dict('os.environ',{'TG_BOT_TOKEN':'fixture','TG_API_ID':'123','TG_API_HASH':'fixture'},clear=True), patch.object(poster,'TelegramBot',return_value=bot):
                        with self.assertRaises(ValueError):
                            asyncio.run(poster.publish(folder/'banner.png',apk,digest,'caption','file',[],receipt=receipt))
                    self.assertEqual(receipt.state['stage'],'not_sent')
                    client.upload_file.assert_not_awaited()
                    bot.send_photo.assert_not_called()

    def test_dry_run_never_creates_receipt_or_uses_transport(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            args,_,_=live_args(folder)
            with patch.dict('os.environ',{},clear=True), patch.object(poster,'publish',new_callable=AsyncMock) as send:
                self.assertEqual(poster.main([*args,'--dry-run']),0)
            send.assert_not_awaited()
            self.assertTrue((folder/'banner.png').is_file())
            self.assertFalse((folder/'receipt.json').exists())

    def test_banner_output_cannot_overwrite_verified_asset(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            args,release,ref=live_args(folder)
            apk,digest=poster.verify_release(TAG,SHA,release,ref,folder)
            args[args.index('--banner')+1]=str(apk)
            with patch.object(poster,'publish',new_callable=AsyncMock) as send:
                self.assertNotEqual(poster.main([*args,'--dry-run']),0)
            send.assert_not_awaited()
            self.assertEqual(poster.file_sha(apk),digest)


if __name__ == '__main__':
    unittest.main()

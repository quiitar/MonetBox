"""Local write-ahead receipt for an optional Stable announcement.

A receipt is not a distributed lock or a Telegram idempotency key.
Never replay a pending send, even if the workflow failed.
"""
from __future__ import annotations

import hashlib
import json
import os
import re
import tempfile
from pathlib import Path

REPOSITORY = 'quiitar/MonetBox'
DESTINATION = '@hackrealese'
TAG = re.compile(r'v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\Z')
SHA = re.compile(r'[a-f0-9]{64}\Z')
COMMIT = re.compile(r'[a-f0-9]{40}\Z')
STAGES = ('not_sent', 'banner_pending', 'banner_confirmed', 'apk_pending', 'complete')


class DeliveryError(RuntimeError):
    """Fixed, safe delivery diagnostic (never includes transport response text)."""


def positive(value):
    return type(value) is int and value > 0


def valid_receipt(state):
    if not isinstance(state, dict):
        return False
    tag = state.get('tag')
    stage = state.get('stage')
    peer = state.get('peer_sha256')
    banner = state.get('banner_id')
    apk = state.get('apk_id')
    if not (
        type(state.get('schema')) is int and state['schema'] == 1
        and state.get('repository') == REPOSITORY
        and state.get('destination') == DESTINATION
        and isinstance(tag, str) and len(tag) <= 24 and TAG.fullmatch(tag)
        and isinstance(state.get('commit'), str) and COMMIT.fullmatch(state['commit'])
        and positive(state.get('release_id'))
        and state.get('apk_name') == f'LxBox-{tag}-universal.apk'
        and positive(state.get('size_bytes')) and state['size_bytes'] <= 300 * 1024 * 1024
        and isinstance(state.get('sha256'), str) and SHA.fullmatch(state['sha256'])
        and positive(state.get('run_id'))
        and type(state.get('run_attempt')) is int and state['run_attempt'] == 1
        and stage in STAGES
        and (peer is None or isinstance(peer, str) and SHA.fullmatch(peer))
        and (stage == 'not_sent' or peer is not None)
    ):
        return False
    if stage in ('not_sent', 'banner_pending'):
        return banner is None and apk is None
    if stage in ('banner_confirmed', 'apk_pending'):
        return positive(banner) and apk is None
    return positive(banner) and positive(apk) and apk != banner


def _sync_directory(path):
    # The Linux Actions runner supports directory fsync. No acknowledged send
    # follows a failed checkpoint.
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def _dump(handle, state):
    json.dump(state, handle, sort_keys=True, indent=2)
    handle.write('\n')
    handle.flush()
    os.fsync(handle.fileno())


class DeliveryReceipt:
    def __init__(self, path, state):
        self.path = Path(path)
        self.state = state

    @classmethod
    def create(cls, path, *, tag, commit, release_id, apk, digest, run_id, run_attempt):
        path = Path(path)
        apk = Path(apk)
        state = dict(
            schema=1, repository=REPOSITORY, destination=DESTINATION, tag=tag,
            commit=commit, release_id=release_id, apk_name=apk.name,
            size_bytes=apk.stat().st_size, sha256=digest, run_id=run_id,
            run_attempt=run_attempt, stage='not_sent', peer_sha256=None,
            banner_id=None, apk_id=None,
        )
        if not valid_receipt(state):
            raise DeliveryError('Invalid delivery receipt metadata')
        try:
            path.parent.mkdir(parents=True, exist_ok=True)
            with path.open('x', encoding='utf-8') as f:
                _dump(f, state)
            _sync_directory(path.parent)
        except FileExistsError:
            raise DeliveryError('Delivery receipt already exists; inspect before any manual recovery') from None
        except OSError:
            raise DeliveryError('Could not create delivery receipt; no publication attempted') from None
        return cls(path, state)

    def bind_peer(self, chat_id):
        if self.state['stage'] != 'not_sent' or self.state['peer_sha256'] is not None or type(chat_id) is not int or chat_id >= 0:
            raise DeliveryError('Invalid verified peer checkpoint')
        self._write({**self.state, 'peer_sha256': hashlib.sha256(str(chat_id).encode('ascii')).hexdigest()})

    def matches_peer(self, chat_id):
        return type(chat_id) is int and chat_id < 0 and self.state['peer_sha256'] == hashlib.sha256(str(chat_id).encode('ascii')).hexdigest()

    def mark(self, stage, *, banner_id=None, apk_id=None):
        current = self.state['stage']
        if STAGES.index(current) == len(STAGES) - 1 or stage != STAGES[STAGES.index(current) + 1]:
            raise DeliveryError('Invalid receipt transition; inspect before any manual recovery')
        if (stage == 'banner_confirmed') != (banner_id is not None) or (stage == 'complete') != (apk_id is not None):
            raise DeliveryError('Invalid message acknowledgement checkpoint')
        state = {**self.state, 'stage': stage}
        if banner_id is not None:
            state['banner_id'] = banner_id
        if apk_id is not None:
            state['apk_id'] = apk_id
        self._write(state)

    def _write(self, state):
        if not valid_receipt(state):
            raise DeliveryError('Invalid receipt checkpoint')
        temporary = None
        try:
            if self.path.is_symlink() or json.loads(self.path.read_text(encoding='utf-8')) != self.state:
                raise DeliveryError('Delivery receipt changed; stop and inspect before recovery')
            with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=self.path.parent, prefix='.receipt-', delete=False) as f:
                temporary = Path(f.name)
                _dump(f, state)
            os.replace(temporary, self.path)
            _sync_directory(self.path.parent)
        except (OSError, ValueError):
            raise DeliveryError('Could not save delivery checkpoint; stop and inspect before recovery') from None
        finally:
            if temporary is not None:
                try:
                    temporary.unlink(missing_ok=True)
                except OSError:
                    pass
        self.state = state

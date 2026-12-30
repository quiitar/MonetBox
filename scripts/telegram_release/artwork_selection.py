"""Pure selection plan for future approved MonetBox Stable banner artwork.

The release history is immutable public metadata, not a local mutable counter.
This module does not render artwork, contact services, or publish anything.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
import json
from pathlib import Path

from delivery_receipt import TAG, positive
from seasonal_calendar import holiday_for, parse_published_at

# The exact already-published Stable release is the rotation anchor.
ANCHOR_RELEASE_ID = 502827594
ANCHOR_PUBLISHED_AT = '2026-12-29T18:22:31Z'
ANCHOR_TAG = 'v2.27.5'
ART_COUNT = 21
MAX_HISTORY_BYTES = 16 * 1024**2
HISTORY_FIELDS = {'id', 'tag_name', 'published_at', 'draft', 'prerelease'}


@dataclass(frozen=True)
class ArtworkSelection:
    theme: str
    index: int | None = None
    fallback: bool = False

    @property
    def key(self):
        # Opaque (round, position) key. No weekday dependence, asset mapping
        # or visual changes until the corresponding artwork is approved.
        return (1 + self.index // 7, 1 + self.index % 7) if self.index is not None else None


def _stable_tag(value):
    return isinstance(value, str) and len(value) <= 24 and TAG.fullmatch(value) is not None


def _stable_history(releases):
    if type(releases) is not list:
        raise ValueError('Invalid release history snapshot')
    ids, tags = set(), set()
    stable = {}
    for record in releases:
        if type(record) is not dict or set(record) != HISTORY_FIELDS:
            raise ValueError('Invalid release history record')
        identity, tag = record['id'], record['tag_name']
        draft, prerelease = record['draft'], record['prerelease']
        if (
            not positive(identity) or identity in ids or not isinstance(tag, str)
            or not tag or len(tag) > 256 or type(draft) is not bool or type(prerelease) is not bool
        ):
            raise ValueError('Invalid or duplicated release identity')
        ids.add(identity)
        value = record['published_at']
        if value is None and draft:
            continue
        published_at = parse_published_at(value)
        # Non-canonical historical tags and all Beta/RC/draft entries are not
        # ordinary Stable publications in this repository.
        if not draft and not prerelease and _stable_tag(tag):
            if tag in tags:
                raise ValueError('Duplicate Stable release tag')
            tags.add(tag)
            stable[identity] = tag, published_at
    return stable


def _unique_object(pairs):
    value = dict(pairs)
    if len(value) != len(pairs):
        raise ValueError('Duplicate release history JSON key')
    return value


def _read_history(path):
    if path is None:
        raise ValueError('No release history snapshot')
    path = Path(path)
    if not path.is_file():
        raise ValueError('Release history snapshot is not a regular file')
    with path.open('rb') as file:
        raw = file.read(MAX_HISTORY_BYTES + 1)
    if len(raw) > MAX_HISTORY_BYTES:
        raise ValueError('Release history snapshot exceeds size limit')
    return json.loads(raw.decode('utf-8'), object_pairs_hook=_unique_object)


def _rotation_index(history, identity: int, tag: str, current_time: datetime):
    stable = _stable_history(history)
    anchor_time = parse_published_at(ANCHOR_PUBLISHED_AT)
    if stable.get(ANCHOR_RELEASE_ID) != (ANCHOR_TAG, anchor_time) or stable.get(identity) != (tag, current_time):
        raise ValueError('Release history does not contain exact anchor and current release')
    anchor = anchor_time, ANCHOR_RELEASE_ID
    current = current_time, identity
    if current <= anchor:
        raise ValueError('Current release precedes the rotation anchor')
    # Tuple comparisons yield publication order independent of the API order.
    # Every earlier ordinary Stable publication after the anchor counts;
    # neither a holiday nor a failed/skipped Telegram send alters this order.
    ordinal = sum(
        1 for release_id, (_, instant) in stable.items()
        if anchor < (instant, release_id) < current and holiday_for(instant) == 'standard'
    )
    return ordinal % ART_COUNT


def select_artwork(verified_release, history_path=None):
    """Return a holiday, opaque rotation index, or original-banner fallback.

    Only immutable verified Stable metadata may enter the selector. A holiday
    requires no history; an ordinary date requires the complete history with
    matching anchor and current record. Missing or malformed optional history
    must never prevent a verified Stable release announcement.
    """
    try:
        if not isinstance(verified_release, dict):
            raise ValueError('Invalid current release')
        identity = verified_release['id']
        tag = verified_release['tag_name']
        if (
            not positive(identity) or not _stable_tag(tag)
            or verified_release['draft'] is not False or verified_release['prerelease'] is not False
        ):
            raise ValueError('Invalid current Stable release')
        current_time = parse_published_at(verified_release['published_at'])
        theme = holiday_for(current_time)
        if theme != 'standard':
            return ArtworkSelection(theme)
        index = _rotation_index(_read_history(history_path), identity, tag, current_time)
        return ArtworkSelection('rotation', index=index)
    except (OSError, ValueError, TypeError, KeyError, UnicodeError, OverflowError, RecursionError):
        return ArtworkSelection('standard', fallback=True)

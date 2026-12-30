"""Report a local release receipt without reading secrets or contacting Telegram."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from delivery_receipt import valid_receipt


def report(receipt_path, release_path, *, tag, commit, run_id, run_attempt,
           attempted, skipped, outcome, artifact_outcome):
    """Return safe (severity, message) pairs for the Actions summary."""
    if attempted != 'true':
        if skipped == 'missing-credentials' and outcome == 'success':
            return [('warning', 'Skipped: Telegram credentials are not configured.')]
        if skipped == 'disabled' and outcome == 'success':
            return [('notice', 'Skipped: Telegram was disabled for this dispatch.')]
        return [('error', 'Announcement initialization did not complete. Check the workflow; do not assume delivery.')]
    try:
        state = json.loads(Path(receipt_path).read_text(encoding='utf-8'))
        release = json.loads(Path(release_path).read_text(encoding='utf-8'))
        if not valid_receipt(state) or not isinstance(release, dict):
            raise ValueError
        expected = (tag, commit, run_id, run_attempt, release.get('id'))
        actual = (state['tag'], state['commit'], state['run_id'], state['run_attempt'], state['release_id'])
        if actual != expected or release.get('tag_name') != tag or release.get('target_commitish') != commit or release.get('draft') is not False or release.get('prerelease') is not False:
            raise ValueError
        matches = [a for a in release['assets'] if a.get('name') == state['apk_name']]
        if len(matches) != 1 or matches[0].get('digest') != 'sha256:' + state['sha256'] or matches[0].get('size') != state['size_bytes']:
            raise ValueError
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        return [('error', 'Receipt unavailable or inconsistent; delivery is UNKNOWN. Inspect the channel before any manual recovery.')]
    stage = state['stage']
    if stage == 'complete':
        messages = [('notice', f"Confirmed: banner #{state['banner_id']} and silent universal APK #{state['apk_id']}.")]
        if outcome != 'success':
            messages.append(('warning', 'Poster exited unsuccessfully despite confirmed messages. Do not retry publication.'))
    elif stage == 'not_sent':
        messages = [('error', 'No message send was initiated by this receipt; preflight or upload failed. Review before any manual recovery.')]
    elif stage == 'banner_pending':
        messages = [('error', 'Banner delivery is UNKNOWN; no APK send checkpoint. Inspect the channel; do not retry both posts.')]
    elif stage == 'banner_confirmed':
        messages = [('error', f"Banner #{state['banner_id']} confirmed; APK send was not initiated. Do not repost the banner.")]
    else:
        messages = [('error', f"Banner #{state['banner_id']} confirmed; APK delivery is UNKNOWN. Inspect the channel before any recovery.")]
    if artifact_outcome != 'success':
        messages.append(('warning', 'Receipt artifact upload was not confirmed. Preserve and inspect available evidence; never infer that nothing was sent.'))
    return messages


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--receipt', required=True, type=Path)
    parser.add_argument('--release-json', required=True, type=Path)
    parser.add_argument('--tag', required=True)
    parser.add_argument('--commit', required=True)
    parser.add_argument('--run-id', required=True, type=int)
    parser.add_argument('--run-attempt', required=True, type=int)
    parser.add_argument('--attempted', required=True)
    parser.add_argument('--skipped', required=True)
    parser.add_argument('--outcome', required=True)
    parser.add_argument('--artifact-outcome', required=True)
    parser.add_argument('--summary', required=True, type=Path)
    args = parser.parse_args()
    messages = report(args.receipt, args.release_json, tag=args.tag, commit=args.commit,
                      run_id=args.run_id, run_attempt=args.run_attempt, attempted=args.attempted,
                      skipped=args.skipped, outcome=args.outcome, artifact_outcome=args.artifact_outcome)
    with args.summary.open('a', encoding='utf-8') as summary:
        summary.write('## Telegram Stable announcement\n\n')
        for level, message in messages:
            print(f'::{level}::{message}')
            summary.write('- ' + message + '\n')
        summary.write('\nGitHub Release and OTA manifest are independent of this optional announcement.\n')


if __name__ == '__main__':
    main()

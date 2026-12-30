"""Pure UTC holiday/ordered release artwork selection; no network or asset changes."""
from datetime import datetime
import json
import shutil
import subprocess
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import poster
from artwork_selection import ANCHOR_RELEASE_ID, ANCHOR_PUBLISHED_AT, ArtworkSelection, select_artwork
from seasonal_calendar import parse_published_at, holiday_for, LUNAR_NEW_YEAR, western_easter, eastern_easter
from test_poster import fixture, TAG, SHA

ANCHOR = dict(id=502827594,tag_name='v2.27.5',published_at='2026-12-29T18:22:31Z',draft=False,prerelease=False)
FIRST=600000000
STAMP='2027-01-08T12:00:00Z'

def record(i,stamp=STAMP,tag=None,**changes):
    return dict(id=FIRST+i,tag_name=tag or f'v2.28.{i}',published_at=stamp,draft=False,prerelease=False)|changes

def history():
    return [record(i) for i in reversed(range(22))] + [
        record(90,'2027-01-01T12:00:00Z'),record(91,'2027-01-06T12:00:00Z'),
        record(92,'2027-01-08T11:00:00Z',tag='v2.28.92-rc.1',prerelease=True),
        record(93,None,draft=True),record(94,'2027-01-08T11:00:00Z',tag='older-release'),
        record(95,'2026-12-01T12:00:00Z'),dict(ANCHOR),
    ]

class ArtworkSelectionTest(unittest.TestCase):
    def select(self,current,rows=None):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'history.json'
            if rows is not None:
                path.write_text(json.dumps(rows))
            return select_artwork(current,path)

    def test_exact_anchor(self):
        self.assertEqual(ANCHOR_RELEASE_ID,ANCHOR['id'])
        self.assertEqual(ANCHOR_PUBLISHED_AT,ANCHOR['published_at'])

    def test_21_positions_by_publication_not_weekday_and_wrap(self):
        data=history()
        for i in range(22):
            with self.subTest(i=i):
                selection=self.select(record(i),data)
                self.assertEqual(selection.theme,'rotation')
                self.assertEqual(selection.index,i%21)
                self.assertEqual(selection.key,(1+(i%21)//7,1+i%7))
                self.assertFalse(selection.fallback)

    def test_instant_then_numeric_id(self):
        rows=[dict(ANCHOR),record(3,'2027-07-14T11:59:59Z'),
              record(1,'2027-07-14T12:00:00Z'),record(2,'2027-07-14T14:00:00+02:00')]
        for i,ordinal in ((3,0),(1,1),(2,2)):
            current=next(row for row in rows if row['id']==FIRST+i)
            self.assertEqual(self.select(current,rows).index,ordinal)

    def test_all_holiday_windows_excluded_from_rotation(self):
        holidays=[('2027-01-01T12:00:00Z','new-year'),('2027-01-06T12:00:00Z','christmas'),
                  ('2027-02-06T12:00:00Z','lunar-new-year'),('2027-02-14T12:00:00Z','valentine'),
                  ('2027-03-08T12:00:00Z','spring'),('2027-04-01T12:00:00Z','april-fools'),
                  ('2027-03-28T12:00:00Z','easter'),('2027-05-02T12:00:00Z','easter'),
                  ('2027-10-31T12:00:00Z','halloween'),('2027-12-25T12:00:00Z','christmas')]
        rows=[dict(ANCHOR)]
        for i,(stamp,theme) in enumerate(holidays):
            current=record(i,stamp)
            rows.append(current)
            selection=self.select(current,None)
            self.assertEqual(selection.theme,theme)
            self.assertIsNone(selection.index)
            self.assertFalse(selection.fallback)
        current=record(99,'2028-01-08T12:00:00Z')
        self.assertEqual(self.select(current,[*rows,current]).index,0)

    def test_invalid_or_missing_history_uses_original(self):
        current=record(0)
        base=[dict(ANCHOR),current]
        cases=(None,[],base[1:],[dict(ANCHOR,published_at='2026-12-29T18:22:30Z'),current],
               [dict(ANCHOR,tag_name='v2.27.4'),current],
               [dict(ANCHOR,prerelease=True),current],
               base+[current],[ANCHOR,dict(current,tag_name='v2.28.1')],
               [ANCHOR,dict(current,published_at='2027-01-08T12:00:01Z')],
               [ANCHOR,dict(current,prerelease=True)],base+[record(1,'2027-02-30T00:00:00Z')],
               base+[record(1,None)],base+[record(1,draft='false')],
               base+[record(1,id=True)],base+[dict(record(1),unexpected='metadata')],
               base+[record(1,tag=current['tag_name'])],{},['not a record'])
        for rows in cases:
            with self.subTest(rows=rows):
                selection=self.select(current,rows)
                self.assertEqual(selection.theme,'standard')
                self.assertIsNone(selection.index)
                self.assertTrue(selection.fallback)

    def test_invalid_current_or_before_anchor_falls_back(self):
        for current in (record(0,'2026-12-01T00:00:00Z'),record(0,None),record(0,'2027-01-08T12:00:00'),
                        record(0,prerelease=True),record(0,draft=True),record(0,tag='beta-release'),
                        record(0,id=True)):
            with self.subTest(current=current):
                selection=self.select(current,[ANCHOR,current])
                self.assertEqual(selection.theme,'standard')
                self.assertTrue(selection.fallback)

    def test_invalid_json_and_duplicate_object_key_fallback(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'history.json'
            for data in (b'not JSON',b'\xff',b'[{"id":1,"id":2}]',b'[[[]]]'):
                path.write_bytes(data)
                self.assertTrue(select_artwork(record(0),path).fallback)

    def test_nonregular_optional_history_is_not_opened(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            with patch.object(Path,'open') as read:
                selection=select_artwork(record(0),folder)
                read.assert_not_called()
            self.assertTrue(selection.fallback)

    def test_calendar_boundaries_and_utc_normalization(self):
        cases={'2026-12-23T23:59:59Z':'standard','2026-12-24T00:00:00Z':'christmas',
               '2026-12-27T00:00:00Z':'standard','2026-12-28T00:00:00Z':'standard',
               '2026-12-29T00:00:00Z':'new-year','2027-01-06T00:00:00Z':'christmas',
               '2027-01-08T00:00:00Z':'standard','2027-02-05T00:00:00Z':'lunar-new-year',
               '2027-02-08T23:59:59Z':'lunar-new-year','2027-02-09T00:00:00Z':'standard',
               '2027-02-13T00:00:00Z':'valentine','2027-02-16T00:00:00Z':'standard',
               '2027-03-07T00:00:00Z':'spring','2027-03-10T00:00:00Z':'standard',
               '2027-03-31T23:59:59Z':'standard','2027-04-01T00:00:00Z':'april-fools',
               '2027-10-30T00:00:00Z':'halloween','2027-11-02T00:00:00Z':'standard',
               '2027-01-08T00:30:00+02:00':'christmas'}
        for timestamp,theme in cases.items():
            self.assertEqual(holiday_for(parse_published_at(timestamp)),theme,timestamp)
        self.assertEqual(set(LUNAR_NEW_YEAR),set(range(2026,2101)))
        self.assertEqual(str(western_easter(2027)),'2027-03-28')
        self.assertEqual(str(eastern_easter(2027)),'2027-05-02')
        for timestamp in (None,'2027-01-08T12:00:00','2027-02-30T12:00:00Z','2027-01-08T12:00:00-00:00'):
            with self.assertRaises(ValueError): parse_published_at(timestamp)
        with self.assertRaises(ValueError): holiday_for(datetime(2027,1,1))

    def test_dry_run_history_is_optional_and_original_renderer_unchanged(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            release,ref=fixture(folder)
            release['published_at']=STAMP
            (folder/'release.json').write_text(json.dumps(release))
            (folder/'ref.json').write_text(json.dumps(ref))
            history=folder/'history.json'
            args=['--tag',TAG,'--commit',SHA,'--release-json',str(folder/'release.json'),'--tag-ref-json',str(folder/'ref.json'),
                  '--assets-dir',str(folder),'--banner',str(folder/'banner.png'),'--release-history',str(history),'--dry-run']
            with patch.object(poster,'generate_banner') as render,patch.object(poster,'publish') as publish:
                self.assertEqual(poster.main(args),0)
                render.assert_called_once_with(TAG,folder/'banner.png')
                publish.assert_not_called()
            self.assertFalse(history.exists())

    def test_real_stock_render_is_identical_when_selected_art_unavailable(self):
        with tempfile.TemporaryDirectory() as d:
            folder=Path(d)
            release,ref=fixture(folder)
            release['published_at']=STAMP
            (folder/'release.json').write_text(json.dumps(release))
            (folder/'ref.json').write_text(json.dumps(ref))
            history=folder/'history.json'
            history.write_text(json.dumps([ANCHOR,{key:release[key] for key in ('id','tag_name','published_at','draft','prerelease')}]))
            banner=folder/'banner.png'
            args=['--tag',TAG,'--commit',SHA,'--release-json',str(folder/'release.json'),'--tag-ref-json',str(folder/'ref.json'),
                  '--assets-dir',str(folder),'--banner',str(banner),'--dry-run']
            with patch.object(poster,'publish') as publish:
                self.assertEqual(poster.main(args),0)
                baseline=poster.file_sha(banner)
                with patch.dict('sys.modules',{'resonance_banner':None}):
                    self.assertEqual(poster.main([*args,'--release-history',str(history)]),0)
                self.assertEqual(poster.file_sha(banner),baseline)
                publish.assert_not_called()

    def test_oversized_optional_history_falls_back_with_bounded_read(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'history.json'
            path.write_bytes(b'[' + b' '*32 + b']')
            with patch('artwork_selection.MAX_HISTORY_BYTES',16):
                self.assertTrue(select_artwork(record(0),path).fallback)

    @unittest.skipUnless(shutil.which('bash') and shutil.which('jq'),'Workflow uses bash + jq on Linux')
    def test_workflow_history_pagination_and_failure_are_optional(self):
        workflow=(poster.ROOT/'.github/workflows/ci.yml').read_text()
        section=workflow.split('  telegram-release:',1)[1]
        self.assertIn("needs.release.result == 'success' && needs.publish-manifest.result == 'success'",section)
        self.assertIn('github.run_attempt == 1',section)
        shell='history="$assets/release-history.json"'+section.split('history="$assets/release-history.json"',1)[1].split('      - name: Preserve Telegram delivery receipt',1)[0]
        cases=[('ok',True,True,True),('partial',True,False,False),('invalid',True,False,False),
               ('wrong_commit',False,False,False),('wrong_tag_ref',False,False,False),
               ('partial_cleanup_failed',True,True,False)]
        for mode,expect_call,expect_file,expect_history_arg in cases:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as d:
                folder=Path(d)
                release,ref=fixture(folder)
                if mode=='wrong_commit': release['target_commitish']='b'*40
                if mode=='wrong_tag_ref': ref['object']['sha']='b'*40
                (folder/'release.json').write_text(json.dumps(release))
                (folder/'tag-ref.json').write_text(json.dumps(ref))
                first=[{**ANCHOR,'ignored':'projected away'}]
                second=[record(0)]
                payload=json.dumps(first)+'\n'+json.dumps(second)+'\n'
                script = '''set -euo pipefail
gh() {
  test "$1" = api
  test "$2" = --paginate
  test "$3" = "repos/quiitar/MonetBox/releases?per_page=100"
  touch "$assets/called"
  if [ "$MODE" = invalid ]; then printf '%s\n' '{"not":"an array"}'; return 0; fi
  printf '%s' "$PAGES"
  if [ "$MODE" = partial ] || [ "$MODE" = partial_cleanup_failed ]; then return 1; fi
}
rm() {
  if [ "$MODE" = partial_cleanup_failed ]; then
    touch "$assets/cleanup-failed"
    return 1
  fi
  command rm "$@"
}
python3() {
  if [ "$1" = -m ] && [ "$2" = pip ]; then return 0; fi
  test "$1" = scripts/telegram_release/poster.py
  printf '%s\n' "$@" > "$assets/poster-arguments"
}
''' + shell + '\necho continued\n'
                env={'PATH':'/usr/bin:/bin','assets':str(folder),'GITHUB_REPOSITORY':'quiitar/MonetBox',
                     'RELEASE_TAG':TAG,'GITHUB_SHA':SHA,'MODE':mode,'PAGES':payload,'RUNNER_TEMP':str(folder)}
                result=subprocess.run(['bash','-c',script],env=env,capture_output=True,text=True,check=True)
                self.assertIn('continued',result.stdout)
                self.assertEqual((folder/'called').exists(),expect_call)
                path=folder/'release-history.json'
                self.assertEqual(path.exists(),expect_file)
                if expect_file:
                    self.assertEqual(json.loads(path.read_text()),[ANCHOR,record(0)])
                if mode=='partial_cleanup_failed':
                    self.assertTrue((folder/'cleanup-failed').is_file())
                arguments=(folder/'poster-arguments').read_text().splitlines()
                self.assertEqual('--release-history' in arguments,expect_history_arg)
                if expect_history_arg:
                    self.assertEqual(arguments[arguments.index('--release-history')+1],str(path))
                else:
                    self.assertNotIn(str(path),arguments)
                    self.assertIn('original banner retained',result.stdout)

if __name__=='__main__': unittest.main()

"""Offline selector/renderer integration. No network or production art mutation."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
import json
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

from PIL import Image
import poster
from artwork_selection import ArtworkSelection, ANCHOR_RELEASE_ID, ANCHOR_TAG, ANCHOR_PUBLISHED_AT
from test_poster import TAG,SHA,fixture

HOLIDAYS=('new-year','christmas','lunar-new-year','valentine','spring','easter','april-fools','halloween')


def image_fixture(tag, output, key, *, fallback_to_default):
    if fallback_to_default:
        raise AssertionError('The publisher must own the stock fallback')
    Image.new('RGB',(1200,630),(42,71,93)).save(output,format='PNG')


def fake_renderers(rotation=image_fixture, holiday=image_fixture):
    return SimpleNamespace(generate_resonance_banner=Mock(side_effect=rotation),
                           generate_resonance_holiday_banner=Mock(side_effect=holiday))


class RenderSelectionTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder=Path(self.temp.name)
        self.output=self.folder/'banner.png'

    def render(self, selection, renderers, tag=TAG):
        with patch.dict(sys.modules,{'resonance_banner':renderers}),redirect_stdout(StringIO()):
            return poster.render_release_banner(tag,self.output,selection)

    def test_exact_rotation_positions_and_holiday_precedence(self):
        renderers=fake_renderers()
        for i in range(21):
            self.assertEqual(self.render(ArtworkSelection('rotation',i),renderers),'rotation')
            args,kwargs=renderers.generate_resonance_banner.call_args
            self.assertEqual((args[0],args[2]),(TAG,i))
            self.assertNotEqual(args[1],self.output)
            self.assertFalse(kwargs['fallback_to_default'])
        for theme in HOLIDAYS:
            self.assertEqual(self.render(ArtworkSelection(theme),renderers),theme)
            args,kwargs=renderers.generate_resonance_holiday_banner.call_args
            self.assertEqual((args[0],args[2]),(TAG,theme))
            self.assertFalse(kwargs['fallback_to_default'])
        self.assertEqual(renderers.generate_resonance_banner.call_count,21)
        self.assertEqual(renderers.generate_resonance_holiday_banner.call_count,8)
        with Image.open(self.output) as im:
            self.assertEqual((im.format,im.size,im.mode),('PNG',(1200,630),'RGB'))
        self.assertEqual([p.name for p in self.folder.iterdir()],['banner.png'])

    def test_standard_selection_uses_original_without_importing_candidate(self):
        renderers=fake_renderers()
        with patch.object(poster,'generate_banner') as stock:
            self.assertEqual(self.render(ArtworkSelection('standard',fallback=True),renderers),'standard')
            stock.assert_called_once_with(TAG,self.output)
        renderers.generate_resonance_banner.assert_not_called()
        renderers.generate_resonance_holiday_banner.assert_not_called()

    def test_missing_or_corrupt_asset_falls_back_to_real_original(self):
        baseline=self.folder/'baseline.png'
        poster.generate_banner(TAG,baseline)
        cases=['missing-module','missing-file','bad-format','bad-size','bad-mode','truncated','exception-after-write']
        def corrupt(tag,output,key,**kwargs):
            if case=='missing-file': return
            if case=='bad-format':
                Image.new('RGB',(1200,630)).save(output,format='JPEG')
            elif case=='bad-size':
                Image.new('RGB',(20,20)).save(output,format='PNG')
            elif case=='bad-mode':
                Image.new('RGBA',(1200,630)).save(output,format='PNG')
            elif case=='truncated':
                output.write_bytes(b'broken image fixture')
            else:
                Image.new('RGB',(1200,630)).save(output,format='PNG')
                raise RuntimeError('private fixture detail')
        for case in cases:
            with self.subTest(case=case):
                renderers=None if case=='missing-module' else fake_renderers(rotation=corrupt)
                self.assertEqual(self.render(ArtworkSelection('rotation',0),renderers),'standard')
                self.assertEqual(poster.file_sha(self.output),poster.file_sha(baseline))
                self.assertEqual(sorted(p.name for p in self.folder.iterdir()),['banner.png','baseline.png'])

    def test_invalid_key_does_not_invoke_candidate(self):
        renderers=fake_renderers()
        for selection in (ArtworkSelection('rotation',-1),ArtworkSelection('rotation',21),
                          ArtworkSelection('rotation',True),ArtworkSelection('unknown')):
            with patch.object(poster,'generate_banner') as stock:
                self.assertEqual(self.render(selection,renderers),'standard')
                stock.assert_called_once_with(TAG,self.output)
        renderers.generate_resonance_banner.assert_not_called()
        renderers.generate_resonance_holiday_banner.assert_not_called()

    def test_stock_fallback_cannot_overwrite_approved_artwork_alias(self):
        art_dir=self.folder/'artwork'
        art_dir.mkdir()
        source=art_dir/'approved.jpg'
        source.write_bytes(b'approved synthetic fixture')
        self.output.hardlink_to(source)
        with patch.object(poster,'ART_DIRS',(art_dir,)),patch.object(poster,'generate_banner') as stock:
            with self.assertRaises(ValueError):
                self.render(ArtworkSelection('standard',fallback=True),None)
            stock.assert_not_called()
        self.assertEqual(source.read_bytes(),b'approved synthetic fixture')

    def test_exact_current_version_reaches_render_and_dry_run_never_publishes(self):
        release,ref=fixture(self.folder)
        release['published_at']='2027-01-08T12:00:00Z'
        release_path=self.folder/'release.json'
        release_path.write_text(json.dumps(release))
        ref_path=self.folder/'ref.json'
        ref_path.write_text(json.dumps(ref))
        history=self.folder/'history.json'
        anchor=dict(id=ANCHOR_RELEASE_ID,tag_name=ANCHOR_TAG,published_at=ANCHOR_PUBLISHED_AT,draft=False,prerelease=False)
        history.write_text(json.dumps([anchor,{key:release[key] for key in anchor}]))
        renderers=fake_renderers()
        args=['--tag',TAG,'--commit',SHA,'--release-json',str(release_path),'--tag-ref-json',str(ref_path),
              '--assets-dir',str(self.folder),'--banner',str(self.output),'--release-history',str(history),'--dry-run']
        with patch.dict(sys.modules,{'resonance_banner':renderers}),patch.object(poster,'publish') as publish,redirect_stdout(StringIO()):
            self.assertEqual(poster.main(args),0)
            publish.assert_not_called()
        self.assertEqual(renderers.generate_resonance_banner.call_args.args[0],TAG)
        self.assertEqual(renderers.generate_resonance_banner.call_args.args[2],0)
        renderers.generate_resonance_holiday_banner.assert_not_called()
        self.assertTrue(self.output.is_file())
        self.assertFalse((self.folder/'receipt.json').exists())


if __name__=='__main__': unittest.main()

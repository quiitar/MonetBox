"""Strict offline CI gate for the complete, reviewed 29-card art collection."""
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import shutil
import unittest
from unittest.mock import patch
from io import StringIO
from contextlib import redirect_stdout

import poster
from test_poster import fixture,TAG,SHA
from artwork_selection import ANCHOR_RELEASE_ID,ANCHOR_TAG,ANCHOR_PUBLISHED_AT

from PIL import Image,ImageChops,ImageColor
import resonance_banner as renderer

HOLIDAYS=('new-year','christmas','lunar-new-year','valentine','spring','easter','april-fools','halloween')


def entries():
    ordinary=[(str(i+1),renderer.DEFAULT_ART,renderer.artwork(i)) for i in range(21)]
    holidays=[(theme,renderer.DEFAULT_HOLIDAY_ART,renderer.holiday_artwork(theme)) for theme in HOLIDAYS]
    return ordinary+holidays


def render(tag,output,key,metadata):
    if 'position' in metadata:
        return renderer.generate_resonance_banner(tag,output,metadata['position']-1,fallback_to_default=False)
    return renderer.generate_resonance_holiday_banner(tag,output,key,fallback_to_default=False)


def luminance(rgb):
    rgb=[v/255 for v in rgb]
    linear=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in rgb]
    return .2126*linear[0]+.7152*linear[1]+.0722*linear[2]


def ratio(a,b):
    low,high=sorted((luminance(a),luminance(b)))
    return (high+.05)/(low+.05)


def p05_fill_contrast(before,after,color,box):
    fg=ImageColor.getrgb(color)
    # Sample opaque text interiors only: anti-alias edges intentionally
    # blend with the artwork and are not a meaningful contrast measurement.
    a=before.crop(box);b=after.crop(box)
    def pixels(im):
        return im.get_flattened_data() if hasattr(im,'get_flattened_data') else im.getdata()
    values=sorted(ratio(fg,old) for old,new in zip(pixels(a),pixels(b))
                  if new==fg and old!=new)
    if not values:
        raise AssertionError('No opaque text interiors in expected field')
    return values[int(.05*len(values))]


class CompleteResonanceCollectionTest(unittest.TestCase):
    def test_exact_complete_unique_manifest_and_source_bytes(self):
        seen=set()
        expected={renderer.DEFAULT_ART:set(),renderer.DEFAULT_HOLIDAY_ART:set()}
        for key,directory,metadata in entries():
            with self.subTest(key=key):
                path=directory/metadata['filename']
                self.assertFalse(path.is_symlink())
                self.assertTrue(path.is_file())
                self.assertLessEqual(path.stat().st_size,5*1024**2)
                self.assertEqual(path.stat().st_size,metadata['size_bytes'])
                digest=sha256(path.read_bytes()).hexdigest()
                self.assertEqual(digest,metadata['sha256'])
                self.assertNotIn(digest,seen)
                seen.add(digest)
                expected[directory].add(path.name)
                with Image.open(path) as src:
                    self.assertEqual((src.format,src.mode,src.size),('JPEG','RGB',(1200,630)))
                    src.verify()
        self.assertEqual(len(seen),29)
        for directory,names in expected.items():
            self.assertEqual({p.name for p in directory.glob('*.jpg')},names)
        self.assertEqual({p.name for p in renderer.DEFAULT_ART.glob('*.json')},
                         {'round-1.json','round-2.json','round-3.json'})
        self.assertEqual({p.name for p in renderer.DEFAULT_HOLIDAY_ART.glob('*.json')},
                         {'holidays-1.json','holidays-2.json'})

    def test_all_29_actual_render_dimensions_text_safe_bounds_and_version_update(self):
        with TemporaryDirectory() as td:
            out=Path(td)/'short.png';long_out=Path(td)/'long.png'
            for key,directory,meta in entries():
                with self.subTest(key=key):
                    with Image.open(directory/meta['filename']) as src: before=src.copy()
                    render('v2.27.5',out,key,meta)
                    render('v1234567.1234567.1234567',long_out,key,meta)
                    with Image.open(out) as short:
                        self.assertEqual((short.format,short.mode,short.size),('PNG','RGB',(1200,630)))
                        first=short.copy()
                    with Image.open(long_out) as long:
                        self.assertEqual((long.format,long.mode,long.size),('PNG','RGB',(1200,630)))
                        second=long.copy()
                    if meta['side']=='left':
                        safe=(55,43,585,590);version_zone=(55,205,585,405)
                        title=(55,45,585,117);version=(55,200,585,400)
                    else:
                        safe=(635,43,1145,590);version_zone=(635,205,1145,405)
                        title=(635,50,1145,124);version=(635,210,1145,400)
                    for bounds,zone in ((ImageChops.difference(before,first).getbbox(),safe),
                                        (ImageChops.difference(before,second).getbbox(),safe),
                                        (ImageChops.difference(first,second).getbbox(),version_zone)):
                        self.assertIsNotNone(bounds)
                        self.assertGreaterEqual(bounds[0],zone[0])
                        self.assertGreaterEqual(bounds[1],zone[1])
                        self.assertLessEqual(bounds[2],zone[2])
                        self.assertLessEqual(bounds[3],zone[3])
                    self.assertGreaterEqual(p05_fill_contrast(before,first,meta['ink'],title),3.0)
                    self.assertGreaterEqual(p05_fill_contrast(before,first,meta['accent'],version),3.0)
                    self.assertGreaterEqual(ratio(ImageColor.getrgb(meta['badge_ink']),ImageColor.getrgb(meta['badge_fill'])),4.5)

    def test_actual_dry_run_uses_exact_rotation_and_holiday_art_without_transport(self):
        anchor=dict(id=ANCHOR_RELEASE_ID,tag_name=ANCHOR_TAG,published_at=ANCHOR_PUBLISHED_AT,draft=False,prerelease=False)
        with TemporaryDirectory() as td:
            folder=Path(td)
            release,ref=fixture(folder)
            release['id']=900000000
            release_path=folder/'release.json';ref_path=folder/'ref.json'
            ref_path.write_text(json.dumps(ref))
            history=folder/'history.json'
            output=folder/'banner.png';expected=folder/'expected.png'
            args=['--tag',TAG,'--commit',SHA,'--release-json',str(release_path),'--tag-ref-json',str(ref_path),
                  '--assets-dir',str(folder),'--banner',str(output),'--release-history',str(history),'--dry-run']
            stamp='2027-01-08T12:00:00Z'
            release['published_at']=stamp
            release_path.write_text(json.dumps(release))
            earlier=[dict(id=700000000+i,tag_name=f'v2.28.{i}',published_at=stamp,draft=False,prerelease=False) for i in range(8)]
            history.write_text(json.dumps([*reversed(earlier),anchor,{key:release[key] for key in anchor}]))
            renderer.generate_resonance_banner(TAG,expected,8,fallback_to_default=False)
            with patch.object(poster,'publish') as publish,redirect_stdout(StringIO()):
                self.assertEqual(poster.main(args),0)
                publish.assert_not_called()
            self.assertEqual(sha256(output.read_bytes()).digest(),sha256(expected.read_bytes()).digest())
            release['published_at']='2027-02-14T12:00:00Z'
            release_path.write_text(json.dumps(release))
            history.write_text('broken optional history')
            renderer.generate_resonance_holiday_banner(TAG,expected,'valentine',fallback_to_default=False)
            with patch.object(poster,'publish') as publish,redirect_stdout(StringIO()):
                self.assertEqual(poster.main(args),0)
                publish.assert_not_called()
            self.assertEqual(sha256(output.read_bytes()).digest(),sha256(expected.read_bytes()).digest())
            self.assertFalse((folder/'receipt.json').exists())

    def test_strict_renderer_refuses_mismatched_hash_size_or_image_metadata(self):
        data=json.loads((renderer.DEFAULT_ART/'round-1.json').read_text())
        metadata=data[0]
        source=renderer.DEFAULT_ART/metadata['filename']
        source_sha=sha256(source.read_bytes()).hexdigest()
        with TemporaryDirectory() as td:
            folder=Path(td)
            art=folder/'art';art.mkdir()
            manifest=art/'round-1.json'
            path=art/metadata['filename']
            output=folder/'banner.png'
            for condition in ('hash','size','wrong-dimension','manifest-order','non-jpeg'):
                with self.subTest(condition=condition):
                    rows=json.loads(json.dumps(data));item=rows[0]
                    shutil.copyfile(source,path)
                    if condition=='hash': item['sha256']='0'*64
                    elif condition=='size': item['size_bytes']+=1
                    elif condition=='manifest-order': rows[0],rows[1]=rows[1],rows[0]
                    else:
                        if condition=='wrong-dimension': Image.new('RGB',(20,20)).save(path,format='JPEG')
                        else: Image.new('RGB',(1200,630)).save(path,format='PNG')
                        item['sha256']=sha256(path.read_bytes()).hexdigest();item['size_bytes']=path.stat().st_size
                    manifest.write_text(json.dumps(rows))
                    with self.assertRaises((ValueError,OSError)):
                        renderer.generate_resonance_banner('v2.27.5',output,0,art_dir=art,fallback_to_default=False)
                    self.assertFalse(output.exists())
        self.assertEqual(sha256(source.read_bytes()).hexdigest(),source_sha)


if __name__=='__main__': unittest.main()

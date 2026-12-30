"""Offline checks for the ordered art renderer, using real approved artwork."""
from pathlib import Path
from tempfile import TemporaryDirectory
from hashlib import sha256
import unittest
import os
from PIL import Image,ImageChops
from scripts.telegram_release import resonance_banner as r
from scripts.telegram_release.banner import generate_banner

class ResonanceTests(unittest.TestCase):
 def test_position_wrap_and_style(self):
  first=r.artwork(0)
  self.assertEqual(first['position'],1)
  self.assertEqual(first['filename'],'01-resonance.jpg')
  self.assertEqual(first,r.artwork(21))
  for bad in (-1,True,'1',None):
   with self.assertRaises(ValueError):r.artwork(bad)
 def test_available_round_art_unique_and_dynamic_text_within_zone(self):
  hashes=set()
  with TemporaryDirectory() as td:
   for index in range(7):
    meta=r.artwork(index);p=r.DEFAULT_ART/meta['filename'];hashes.add(sha256(p.read_bytes()).digest())
    for tag in ('v2.27.5','v123.4567.890','v123456.123456.123456'):
     q=Path(td)/'p.png';r.generate_resonance_banner(tag,q,index,fallback_to_default=False)
     with Image.open(q) as im,Image.open(p) as b:
      self.assertEqual((im.size,im.format),((1200,630),'PNG'))
      x0,y0,x1,y1=ImageChops.difference(im.convert('RGB'),b.convert('RGB')).getbbox()
      left,right=(57,584) if meta['side']=='left' else (630,1145)
      self.assertGreaterEqual(x0,left);self.assertLessEqual(x1,right)
      self.assertGreaterEqual(y0,43);self.assertLessEqual(y1,590)
  self.assertEqual(len(hashes),7)
 def test_missing_or_corrupt_art_falls_back_to_original_bytes(self):
  with TemporaryDirectory() as td:
   root=Path(td);folder=root/'art';folder.mkdir();p=root/'fallback.png';q=root/'stock.png'
   with self.assertWarns(RuntimeWarning):r.generate_resonance_banner('v2.27.5',p,0,art_dir=folder)
   generate_banner('v2.27.5',q)
   self.assertEqual(p.read_bytes(),q.read_bytes())
   with self.assertRaises((ValueError,OSError)):r.generate_resonance_banner('v2.27.5',p,0,art_dir=folder,fallback_to_default=False)
   (folder/'round-1.json').write_text('not json')
   with self.assertWarns(RuntimeWarning):r.generate_resonance_banner('v2.27.5',p,0,art_dir=folder)
   self.assertEqual(p.read_bytes(),q.read_bytes())
 def test_reject_original_file_overwrite_and_invalid_tag(self):
  icon=r.ROOT/'app/assets/icons/app_icon.png';before=sha256(icon.read_bytes()).digest()
  with self.assertRaises(ValueError):r.generate_resonance_banner('v2.27.5',icon,0)
  self.assertEqual(sha256(icon.read_bytes()).digest(),before)
  with TemporaryDirectory() as td,self.assertRaises(ValueError):r.generate_resonance_banner('v2.27.5-beta.1',Path(td)/'x.png',0)

 def test_hardlink_alias_rejected_before_stock_fallback(self):
  source=r.DEFAULT_ART/r.artwork(0)['filename'];before=sha256(source.read_bytes()).digest()
  with TemporaryDirectory(dir=source.parent.parent) as td:
   alias=Path(td)/'alias.png';os.link(source,alias)
   with self.assertRaises(ValueError):r.generate_resonance_banner('v2.27.5',alias,0)
   self.assertEqual(sha256(source.read_bytes()).digest(),before)
 def test_manifest_and_selected_bytes_validation(self):
  import json,shutil
  with TemporaryDirectory() as td:
   root=Path(td);folder=root/'art';folder.mkdir();source=r.DEFAULT_ART/r.artwork(0)['filename']
   meta=r.artwork(0);entries=[dict(r.artwork(i)) for i in range(7)]
   (folder/'round-1.json').write_text(json.dumps(entries));shutil.copyfile(source,folder/meta['filename'])
   output=root/'monet-test-validated.png'
   try:
    r.generate_resonance_banner('v2.27.5',output,0,art_dir=folder,fallback_to_default=False)
    for key,value in [('sha256','0'*64),('size_bytes',meta['size_bytes']+1),('filename','../01-resonance.jpg'),('position',True),('side','middle')]:
     bad=[dict(x) for x in entries];bad[0][key]=value;(folder/'round-1.json').write_text(json.dumps(bad))
     with self.subTest(key=key),self.assertRaises((ValueError,OSError)):r.generate_resonance_banner('v2.27.5',output,0,art_dir=folder,fallback_to_default=False)
    (folder/'round-1.json').write_text(json.dumps(entries[:6]))
    with self.assertRaises(ValueError):r.artwork(0,art_dir=folder)
    (folder/'round-1.json').write_text(json.dumps(entries[::-1]))
    with self.assertRaises(ValueError):r.artwork(0,art_dir=folder)
    (folder/'round-1.json').write_text(json.dumps(entries));(folder/meta['filename']).unlink();(folder/meta['filename']).symlink_to(source)
    with self.assertRaises(ValueError):r.generate_resonance_banner('v2.27.5',output,0,art_dir=folder,fallback_to_default=False)
   finally:output.unlink(missing_ok=True)
 def test_holiday_selector_is_separate_and_fallback_unchanged(self):
  import json,shutil
  with TemporaryDirectory() as td:
   root=Path(td);directory=root/'holidays';directory.mkdir();original=r.artwork(0);source=r.DEFAULT_ART/original['filename']
   entries=[]
   for theme in r.HOLIDAY_ROUNDS[0]:
    filename=theme+'.jpg';shutil.copyfile(source,directory/filename)
    meta={key:value for key,value in original.items() if key!='position'};meta.update(theme=theme,filename=filename,name=theme)
    entries.append(meta)
   (directory/'holidays-1.json').write_text(json.dumps(entries))
   output=root/'holiday.png';r.generate_resonance_holiday_banner('v2.27.5',output,'christmas',art_dir=directory,fallback_to_default=False)
   with Image.open(output) as im:self.assertEqual((im.size,im.format),((1200,630),'PNG'))
   (directory/'christmas.jpg').write_bytes(b'bad image')
   with self.assertWarns(RuntimeWarning):r.generate_resonance_holiday_banner('v2.27.5',output,'christmas',art_dir=directory)
   stock=root/'stock.png';generate_banner('v2.27.5',stock)
   self.assertEqual(output.read_bytes(),stock.read_bytes())

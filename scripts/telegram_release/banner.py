"""Deterministic MonetBox release art using the app's original branded icon and Onest."""
from pathlib import Path
import math
import re

ROOT = Path(__file__).resolve().parents[2]
SIZE = (1200, 630)
TAG = re.compile(r'v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\Z')


def generate_banner(tag: str, output: Path, *, root: Path = ROOT):
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    if not TAG.fullmatch(tag) or len(tag) > 24:
        raise ValueError('Expected canonical stable release tag')
    scale = 2
    w, h = SIZE
    W, H = w*scale, h*scale
    peach = '#FFBDA5'
    cream = '#FFF0E8'
    muted = '#CDB4A8'
    fonts = root/'app/assets/fonts'
    icon_file = root/'app/assets/icons/app_icon.png'
    def font(n, weight='Bold'):
        p = fonts/f'Onest-{weight}.ttf'
        if not p.is_file(): raise ValueError('Onest banner font missing')
        return ImageFont.truetype(str(p), n*scale)
    if not icon_file.is_file(): raise ValueError('MonetBox app icon missing')
    def box(b): return tuple(round(v*scale) for v in b)
    # Subtle, low-contrast espresso-to-copper field, in native brand colors.
    low = Image.new('RGB',(w,h))
    px = low.load()
    for y in range(h):
        for x in range(w):
            v=math.exp(-(((x-976)/480)**2+((y-280)/390)**2)*1.6)
            edge=(x/w)*0.20
            px[x,y]=(round(23+34*v+10*edge),round(17+15*v+4*edge),round(15+9*v+2*edge))
    im = low.resize((W,H),Image.Resampling.BICUBIC).convert('RGBA')
    layer=Image.new('RGBA',(W,H)); d=ImageDraw.Draw(layer)
    # Routing-inspired paths, visually subordinate to the original icon.
    d.arc(box((680,70,1193,580)), 25, 319, fill=(255,189,165,47),width=2*scale)
    d.arc(box((725,115,1148,535)), 205, 158, fill=(255,189,165,72),width=2*scale)
    d.arc(box((650,42,1222,614)), 188, 283, fill=(255,189,165,31),width=2*scale)
    for x,y,r in [(731,181,5),(1134,190,7),(1090,524,5)]:
        d.ellipse(box((x-r,y-r,x+r,y+r)),fill=(255,189,165,155))
    d.line(box((71,543,1127,543)), fill=(255,189,165,39), width=scale)
    im=Image.alpha_composite(im,layer)
    # Floating branded tile, no substitute logo or asset extraction.
    shadow=Image.new('RGBA',(W,H)); sh=ImageDraw.Draw(shadow)
    sh.rounded_rectangle(box((773,147,1113,487)),radius=90*scale,fill=(0,0,0,180))
    shadow=shadow.filter(ImageFilter.GaussianBlur(24*scale))
    im=Image.alpha_composite(im,shadow)
    tile=Image.open(icon_file).convert('RGBA').resize((326*scale,326*scale),Image.Resampling.LANCZOS)
    d=ImageDraw.Draw(im)
    d.rounded_rectangle(box((772,132,1118,478)),radius=93*scale, fill='#5A3428',outline='#A57360',width=2*scale)
    im.alpha_composite(tile,(782*scale,142*scale))
    d=ImageDraw.Draw(im)
    # Title hierarchy optimized for Telegram's small landscape thumbnails.
    d.text(box((69,57)), 'MonetBox', font=font(53), fill=cream,anchor='lt')
    d.text(box((72,125)), 'ANDROID  /  VPN CLIENT',font=font(20,'Medium'),fill=muted,anchor='lt')
    text=tag[1:]
    n=150
    while n>44 and d.textlength(text,font=font(n))>650*scale: n-=2
    d.text(box((66,221)),text,font=font(n),fill=peach,anchor='lt')
    # Pill fits its label, uses app accent pairing and avoids noisy gradients.
    d.rounded_rectangle(box((70,435,270,495)),radius=30*scale,fill=peach)
    d.text(box((170,465)),'STABLE',font=font(26,'Bold'),fill='#301A13',anchor='mm')
    d.text(box((288,467)),'RELEASE',font=font(27,'Medium'),fill=cream,anchor='lm')
    d.text(box((72,575)),'GITHUB  ·  OTA',font=font(18,'Medium'),fill=muted,anchor='lm')
    d.text(box((1128,575)),'#monetbox',font=font(18,'Medium'),fill=peach,anchor='rm')
    output=Path(output); output.parent.mkdir(parents=True,exist_ok=True)
    im.convert('RGB').resize(SIZE,Image.Resampling.LANCZOS).save(output,format='PNG',optimize=True)

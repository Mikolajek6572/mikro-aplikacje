"""Ikony (png 512, ico) i okladki (1280x720 jpg) MikroAplikacji. python narzedzia/grafiki.py"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG1, BG2 = (6, 35, 26), (14, 70, 50)
MINT, GREEN, RED, TEXT = (127, 245, 200), (61, 220, 132), (255, 90, 90), (232, 255, 246)
DARK = (4, 21, 14)
S = 4  # rysowanie w 4x i zmniejszanie = gladkie krawedzie


def grad(w, h, a, b):
    im = Image.new('RGB', (w, h), a)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)))
    return im


def glyph(d, app, x, y, z):
    """Rysuje znak apki w kwadracie (x, y) o boku z."""
    def R(a, b, c, e, **k):
        d.rounded_rectangle([x + a * z, y + b * z, x + c * z, y + e * z], **k)
    w = max(2, int(z * 0.045))
    if app == 'notatnik':
        R(.2, .12, .8, .88, radius=int(z * .06), fill=TEXT)
        d.polygon([(x + .62 * z, y + .12 * z), (x + .8 * z, y + .12 * z), (x + .8 * z, y + .3 * z)], fill=RED)
        for i, ln in enumerate([.5, .42, .5, .32, .46]):
            yy = y + (.3 + i * .11) * z
            d.rounded_rectangle([x + .29 * z, yy, x + (.29 + ln) * z, yy + .045 * z], radius=int(z * .02), fill=GREEN if i == 0 else (90, 150, 125))
    elif app == 'kalkulator':
        R(.2, .1, .8, .9, radius=int(z * .07), fill=TEXT)
        R(.27, .17, .73, .33, radius=int(z * .03), fill=DARK)
        d.text((x + .69 * z, y + .25 * z), '42', fill=MINT, anchor='rm', font=ImageFont.truetype(FONT_B, int(z * .12)))
        cols = [GREEN, (90, 150, 125), (90, 150, 125), RED]
        for r in range(3):
            for c in range(3):
                xx, yy = .27 + c * .16, .39 + r * .16
                R(xx, yy, xx + .13, yy + .12, radius=int(z * .025), fill=cols[c] if r == 0 else ((90, 150, 125) if c < 2 else GREEN))
    elif app == 'stoper':
        cx, cy, r = x + .5 * z, y + .55 * z, .32 * z
        R(.44, .1, .56, .2, radius=int(z * .02), fill=RED)
        d.ellipse([cx - r - w * 2, cy - r - w * 2, cx + r + w * 2, cy + r + w * 2], fill=TEXT)
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=DARK)
        d.pieslice([cx - r * .86, cy - r * .86, cx + r * .86, cy + r * .86], -90, 40, fill=GREEN)
        d.line([cx, cy, cx, cy - r * .75], fill=TEXT, width=w)
        d.ellipse([cx - w * 1.4, cy - w * 1.4, cx + w * 1.4, cy + w * 1.4], fill=TEXT)
    elif app == 'zadania':
        for i in range(3):
            yy = .2 + i * .22
            R(.18, yy, .32, yy + .14, radius=int(z * .03), fill=GREEN if i < 2 else None, outline=GREEN, width=w)
            if i < 2:
                d.line([(x + .21 * z, y + (yy + .07) * z), (x + .245 * z, y + (yy + .11) * z), (x + .3 * z, y + (yy + .025) * z)], fill=DARK, width=w, joint='curve')
            R(.4, yy + .045, .82 if i != 1 else .7, yy + .095, radius=int(z * .025), fill=(90, 150, 125) if i < 2 else TEXT)
        d.text((x + .82 * z, y + .78 * z), '★', fill=RED, anchor='mm', font=ImageFont.truetype(FONT_SYM, int(z * .16)))
    elif app == 'youtube':
        # ekran z przyciskiem odtwarzania (wlasny znak Startax, bez logo YouTube)
        R(.12, .2, .88, .72, radius=int(z * .07), fill=TEXT)
        R(.17, .25, .83, .67, radius=int(z * .05), fill=DARK)
        cx, cy, r = x + .5 * z, y + .46 * z, .15 * z
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=GREEN)
        d.polygon([(cx - r * .35, cy - r * .5), (cx - r * .35, cy + r * .5), (cx + r * .55, cy)], fill=DARK)
        R(.3, .78, .7, .83, radius=int(z * .025), fill=MINT)
        R(.3, .78, .45, .83, radius=int(z * .025), fill=RED)

    elif app == 'multiscreens':
        # dwa tablety: lewy nadaje (mieta), prawy pokazuje (czerwona ramka), strzalka miedzy nimi
        R(.06, .2, .42, .78, radius=int(z * .05), fill=TEXT)
        R(.09, .24, .39, .74, radius=int(z * .03), fill=MINT)
        R(.58, .2, .94, .78, radius=int(z * .05), fill=TEXT)
        R(.61, .24, .91, .74, radius=int(z * .03), fill=DARK)
        R(.66, .3, .86, .68, radius=int(z * .02), outline=RED, width=w)
        d.polygon([(x + .44 * z, y + .44 * z), (x + .52 * z, y + .44 * z), (x + .52 * z, y + .38 * z),
                   (x + .58 * z, y + .49 * z), (x + .52 * z, y + .6 * z), (x + .52 * z, y + .54 * z),
                   (x + .44 * z, y + .54 * z)], fill=GREEN)

FONT_B = 'C:/Windows/Fonts/segoeuib.ttf'
FONT_R = 'C:/Windows/Fonts/segoeui.ttf'
FONT_SYM = 'C:/Windows/Fonts/seguisym.ttf'

APPS = [('notatnik', 'Notatnik'), ('kalkulator', 'Kalkulator'), ('stoper', 'Stoper i minutnik'), ('zadania', 'Lista zadań'), ('youtube', 'YouTube'), ('multiscreens', 'MultiScrEEns')]

TABLET = ('youtube', 'multiscreens')   # tylko na tablet Startax


def icon(app):
    n = 512 * S
    bg = grad(n, n, BG2, BG1)
    mask = Image.new('L', (n, n), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n - 1, n - 1], radius=int(n * .22), fill=255)
    im = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    im.paste(bg, (0, 0), mask)
    d = ImageDraw.Draw(im)
    # kreska Startax na dole
    d.rectangle([n * .2, n * .88, n * .47, n * .9], fill=MINT)
    d.rectangle([n * .47, n * .88, n * .71, n * .9], fill=GREEN)
    d.rectangle([n * .71, n * .88, n * .8, n * .9], fill=RED)
    glyph(d, app, n * .12, n * .06, n * .76)
    return im.resize((512, 512), Image.LANCZOS)


def cover(app, title):
    w, h = 1280 * 2, 720 * 2
    im = grad(w, h, (8, 44, 32), BG1).convert('RGBA')
    glow = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([w * .02, h * .05, w * .5, h * .95], fill=(61, 220, 132, 60))
    im = Image.alpha_composite(im, glow.filter(ImageFilter.GaussianBlur(120)))
    ic = icon(app).resize((int(h * .62), int(h * .62)), Image.LANCZOS)
    im.alpha_composite(ic, (int(w * .08), int(h * .19)))
    d = ImageDraw.Draw(im)
    tx = int(w * .46)
    size = 150 if len(title) < 12 else 112
    d.text((tx, h * .4), title, fill=TEXT, font=ImageFont.truetype(FONT_B, size * 2 // 2 * 1), anchor='ls')
    d.text((tx, h * .52), 'MikroAplikacje', fill=MINT, font=ImageFont.truetype(FONT_B, 64), anchor='ls')
    plats = [('Startax', GREEN)] if app in TABLET else [('Windows', (90, 160, 255)), ('Linux', (255, 201, 60)), ('Startax', GREEN)]
    if app == 'multiscreens':
        plats = [('Windows', (90, 160, 255)), ('Startax', GREEN)]
    for i, (p, c) in enumerate(plats):
        f = ImageFont.truetype(FONT_B, 46)
        bw = d.textlength(p, font=f) + 60
        x0 = tx + sum(d.textlength(q, font=f) + 80 for q in [n for n, _ in plats][:i])
        d.rounded_rectangle([x0, h * .6, x0 + bw, h * .6 + 80], radius=40, outline=c, width=5)
        d.text((x0 + bw / 2, h * .6 + 40), p, fill=c, font=f, anchor='mm')
    d.rectangle([0, h - 14, w * .45, h], fill=MINT)
    d.rectangle([w * .45, h - 14, w * .85, h], fill=GREEN)
    d.rectangle([w * .85, h - 14, w, h], fill=RED)
    return im.convert('RGB').resize((1280, 720), Image.LANCZOS)


for app, title in APPS:
    out = os.path.join(ROOT, 'startax' if app in TABLET else 'apps', app)
    os.makedirs(out, exist_ok=True)
    ic = icon(app)
    ic.save(os.path.join(out, 'icon.png'))
    ic.save(os.path.join(out, 'icon.ico'), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    os.makedirs(os.path.join(ROOT, 'okladki'), exist_ok=True)
    cover(app, title).save(os.path.join(ROOT, 'okladki', app + '.jpg'), quality=82)
print('ok')

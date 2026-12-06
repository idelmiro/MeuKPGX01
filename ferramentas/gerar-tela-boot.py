#!/usr/bin/env python3
"""Draws the MeuKPGX01 boot screen, same idea as MeuPocketGB: black background,
the console name in Nunito Black and a pill-shaped progress bar.

Usage: gerar-tela-boot.py   (from the repository root)
Writes into pacote/boot/:
  bootlogo.bmp               u-boot logo (partition "Volumn"): 680x480, 24-bit,
                             same format as the factory one, name only (no bar)
  meukpgx01/tela-boot.argb   whole 640x480 frame for /dev/fb0 (32-bit ARGB)
  meukpgx01/barra-NNN.argb   only the bar rows, one file per percent
boot-custom.sh writes the frame at the start of the boot and one bar strip per
boot step: dd ... bs=STRIP seek=BAR_Y/BAR_H.
Needs Pillow.
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TTF = os.path.join(ROOT, 'ferramentas/fonte/Nunito.ttf')
OUT = os.path.join(ROOT, 'pacote/boot')
W, H, SS = 640, 480, 4
NAME = 'MeuKPGX01'
BAR_X, BAR_Y, BAR_W, BAR_H = 220, 300, 200, 12   # BAR_Y is a multiple of BAR_H (dd seek)
PERCENTS = (0, 10, 25, 40, 50, 60, 70, 80, 90, 100)
GRAY = (40, 40, 40)


def frame(pct, bar=True, sub=None):
    im = Image.new('RGB', (W * SS, H * SS), (0, 0, 0))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(TTF, 60 * SS)
    f.set_variation_by_name('Black')
    d.text((W / 2 * SS, 208 * SS), NAME, font=f, fill=(255, 255, 255), anchor='mm')
    if sub:
        f2 = ImageFont.truetype(TTF, 26 * SS)
        f2.set_variation_by_name('Bold')
        d.text((W / 2 * SS, 300 * SS), sub, font=f2, fill=(170, 170, 170), anchor='mm')
    if not bar:
        return im.resize((W, H), Image.LANCZOS)
    r = BAR_H * SS // 2
    d.rounded_rectangle([BAR_X * SS, BAR_Y * SS, (BAR_X + BAR_W) * SS - 1, (BAR_Y + BAR_H) * SS - 1],
                        radius=r, fill=GRAY)
    if pct:
        w = max(BAR_H, BAR_W * pct // 100)
        d.rounded_rectangle([BAR_X * SS, BAR_Y * SS, (BAR_X + w) * SS - 1, (BAR_Y + BAR_H) * SS - 1],
                            radius=r, fill=(255, 255, 255))
    return im.resize((W, H), Image.LANCZOS)


def argb(im, y0=0, y1=H):  # fb0 is 32-bit ARGB, little endian: B G R A in memory
    b, g, r = im.crop((0, y0, W, y1)).split()[::-1]
    a = Image.new('L', (W, y1 - y0), 255)
    return Image.merge('RGBA', (b, g, r, a)).tobytes()


def main():
    os.makedirs(os.path.join(OUT, 'meukpgx01'), exist_ok=True)
    first = frame(0)
    logo = Image.new('RGB', (680, 480), (0, 0, 0))   # factory logo size; picture centered
    logo.paste(frame(0, bar=False), (20, 0))
    logo.save(os.path.join(OUT, 'bootlogo.bmp'))
    open(os.path.join(OUT, 'meukpgx01/tela-boot.argb'), 'wb').write(argb(first))
    for pct in PERCENTS:
        open(os.path.join(OUT, 'meukpgx01/barra-%03d.argb' % pct), 'wb').write(argb(frame(pct), BAR_Y, BAR_Y + BAR_H))
    frame(60).save(os.path.join(ROOT, 'docs/tela-boot.png'))
    # power-off screen, written by MinUI (PLAT_powerOff) and the Tools pak
    off = frame(0, bar=False, sub='Desligando...')
    res = os.path.join(ROOT, 'pacote/minui/.system/res')
    os.makedirs(res, exist_ok=True)
    open(os.path.join(res, 'desligando.argb'), 'wb').write(argb(off))
    off.save(os.path.join(ROOT, 'docs/tela-desligando.png'))
    # same screen in English (Tools > Idioma - Language)
    open(os.path.join(res, 'desligando-en.argb'), 'wb').write(argb(frame(0, bar=False, sub='Shutting down...')))


if __name__ == '__main__':
    main()

"""Cut the moving parts out of painted avatar frames, so the app can move them (app/lib/widgets/frame_motion.dart).

    python3 media/ai-art/frame_layers.py app/assets/store

Wing frames -> <id>_base.webp (ring, top and bottom ornaments) + <id>_l.webp / <id>_r.webp (left / right wing).
Snake frames -> <id>_base.webp (body) + <id>_head.webp (head).
Masks are soft (blurred) so the cut can't be seen when a part moves a few degrees.
The numbers here must match the pivots in frame_motion.dart.
"""
import os, sys
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC = sys.argv[1]
OUT = os.path.join(SRC, 'layers')
os.makedirs(OUT, exist_ok=True)
S = 512

# id: (ring radius, wing half-angle in degrees, centre height of the wing wedge)  — all as a share of the width
WINGS = {
    'frame_amethyst': (.37, 55, .5),
    'frame_seraph': (.425, 70, .5),
    'pframe_inferno': (.36, 50, .55),
    'frame_fire': (.375, 55, .5),
    'frame_laurel': (.325, 55, .5),
}
# id: (head centre x, y, radius)
SNAKES = {
    'pframe_dragon': (.70, .20, .15),
    'frame_serpent': (.64, .17, .14),
}


def sector(side, core, half, cy):
    yy, xx = np.mgrid[0:S, 0:S] / S
    dx, dy = (xx - .5) * side, yy - cy
    ang = np.degrees(np.arctan2(np.abs(dy), np.maximum(dx, 1e-6)))
    d = np.hypot(xx - .5, yy - .5)
    m = ((dx > 0) & (ang < half) & (d > core)).astype(np.uint8) * 255
    return Image.fromarray(m, 'L').filter(ImageFilter.GaussianBlur(6))


def disc(cx, cy, r):
    m = Image.new('L', (S, S), 0)
    ImageDraw.Draw(m).ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=255)
    return m.filter(ImageFilter.GaussianBlur(8))


def masked(im, m):
    out = im.copy()
    out.putalpha(ImageChops.multiply(im.getchannel('A'), m))
    return out


def inv(m):
    return m.point(lambda v: 255 - v)


def save(im, name):
    im.save(os.path.join(OUT, name + '.webp'), 'WEBP', quality=88, method=6)


for fid, (core, half, cy) in WINGS.items():
    im = Image.open(os.path.join(SRC, fid + '.webp')).convert('RGBA').resize((S, S), Image.LANCZOS)
    ml, mr = sector(-1, core, half, cy), sector(1, core, half, cy)
    save(masked(im, ImageChops.multiply(inv(ml), inv(mr))), fid + '_base')
    save(masked(im, ml), fid + '_l')
    save(masked(im, mr), fid + '_r')
    print(fid, 'wings')

for fid, (hx, hy, hr) in SNAKES.items():
    im = Image.open(os.path.join(SRC, fid + '.webp')).convert('RGBA').resize((S, S), Image.LANCZOS)
    m = disc(hx, hy, hr)
    save(masked(im, inv(m)), fid + '_base')
    save(masked(im, m), fid + '_head')
    print(fid, 'snake')

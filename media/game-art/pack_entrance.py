"""Turns rendered entrance frames into app assets.

    python3 pack_entrance.py <render_dir> <out_dir> <art_name> [thumb_id]

render_dir: frame_0001.png .. frame_0060.png (540x960 RGBA) and, for cars, lights_1.json.
Writes <out_dir>/<art_name>/f_01..f_60.webp at 360x640 (rendered bigger, scaled down = sharper),
<out_dir>/thumb_<thumb_id>.webp (store picture: the object at its best frame, cropped wide),
and <out_dir>/<art_name>/heads.json (headlight positions for the app, cars only).
"""
import sys, os, json, glob
from PIL import Image

src, out, art = sys.argv[1], sys.argv[2], sys.argv[3]
thumb_id = sys.argv[4] if len(sys.argv) > 4 else None
dst = os.path.join(out, art)
os.makedirs(dst, exist_ok=True)
frames = sorted(glob.glob(os.path.join(src, 'frame_*.png')))
assert len(frames) == 60, f'{len(frames)} frames in {src}'
best, best_area = None, -1
for i, f in enumerate(frames, 1):
    im = Image.open(f).convert('RGBA')
    pw = int(os.environ.get('PACK_W', '360'))  # the animals are packed bigger so their fur stays sharp
    small = im.resize((pw, pw * 16 // 9), Image.LANCZOS)
    small.save(os.path.join(dst, f'f_{i:02d}.webp'), 'WEBP', quality=82, method=6)
    if 30 <= i <= 44:
        bb = im.getchannel('A').point(lambda a: 255 if a > 60 else 0).getbbox()
        if bb:
            area = (bb[2] - bb[0]) * (bb[3] - bb[1])
            if area > best_area:
                best, best_area = (im, bb), area
# things that keep moving look sharpest where they cross the middle (frame 40)
FIXED = {'cheetah': 40, 'panther': 40, 'jet': 37, 'rocket': 34}
if art in FIXED:
    im = Image.open(frames[FIXED[art] - 1]).convert('RGBA')
    best = (im, im.getchannel('A').point(lambda a: 255 if a > 60 else 0).getbbox())
if thumb_id and best:
    im, bb = best
    x0, y0, x1, y1 = bb
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    # tall things (the rocket): show the top part big instead of the whole thin rocket
    if (y1 - y0) > (x1 - x0) * 3:
        y1 = y0 + (x1 - x0) * 3
        cy = (y0 + y1) / 2
    w = max(x1 - x0, (y1 - y0) * 2.4) * 1.12
    h = w / 2.4
    crop = im.crop((int(cx - w / 2), int(cy - h / 2), int(cx + w / 2), int(cy + h / 2)))
    crop.resize((320, 133), Image.LANCZOS).save(os.path.join(out, f'thumb_{thumb_id}.webp'), 'WEBP', quality=86, method=6)
lights = os.path.join(src, 'lights_1.json')
if os.path.exists(lights):
    d = json.load(open(lights))
    heads = [[round(v, 3) for v in (d[str(i)][0][0], d[str(i)][0][1], d[str(i)][1][0], d[str(i)][1][1])] for i in range(1, 61)]
    json.dump(heads, open(os.path.join(dst, 'heads.json'), 'w'))
print('packed', art, len(frames), 'frames')

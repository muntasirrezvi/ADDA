"""Turn stock effect videos (black or green background) into transparent WebP frame
sequences for the Adda app: assets/fx/<name>/f_01.webp ...

Sources (Pixabay Content License, free for use in the app; do not resell the clips on their own),
pixabay.com/videos/<id>: hearts 250627, petals 33400, fireworks 41865, blueburst 175299,
redburst 175298, ring 180380, goldrain 102436, embers 106366, flame 127967.
Usage: python3 make_fx.py <folder with the .mp4 files> assets/fx [names...]

Black background: alpha comes from brightness (an "unscreen"), so the effect looks the
same over the room as it did over black. Green screen: alpha from green dominance.
"""
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SRC = Path(sys.argv[1])
OUT = Path(sys.argv[2])
ONLY = set(sys.argv[3:])

# name: source, start (s), seconds, fps, crop ('portrait' 9:16 | 'square' | 'wide'), out width,
#       key ('black' | 'green'), black point (0-1) removed before keying, alpha gain
FX = {
    'hearts':    dict(src='hearts.mp4',    start=20,  secs=3.0, fps=16, crop='portrait', w=360, key='black', bp=.04, gain=2.2),
    'petals':    dict(src='petals.mp4',    start=6,   secs=3.0, fps=16, crop='portrait', w=360, key='green'),
    'fireworks': dict(src='fireworks.mp4', start=1.0, secs=3.0, fps=12, crop='wide',     w=560, key='black', bp=.09, gain=2.6),
    'blueburst': dict(src='blueburst.mp4', start=0.55, secs=1.25, fps=20, crop='square', w=360, key='black', bp=.05, gain=1.3),
    'redburst':  dict(src='redburst.mp4',  start=0.6, secs=1.8, fps=24, crop='square',   w=360, key='black', bp=.03, gain=1.5),
    'ring':      dict(src='ring.mp4',      start=0.6, secs=2.4, fps=20, crop='square',   w=360, key='black', bp=.10, gain=1.3),
    'goldrain':  dict(src='goldrain.mp4',  start=3,   secs=3.0, fps=12, crop='portrait', w=360, key='black', bp=.05, gain=1.3),
    'embers':    dict(src='embers.mp4',    start=3,   secs=3.0, fps=16, crop='portrait', w=360, key='black', bp=.06, gain=1.4),
    'flame':     dict(src='flame.mp4',     start=2,   secs=2.0, fps=16, crop='portrait', w=360, key='black', bp=.05, gain=1.2),
}


def frames(cfg):
    src = SRC / cfg['src']
    probe = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries', 'stream=width,height', '-of', 'json', str(src)]))
    sw, sh = probe['streams'][0]['width'], probe['streams'][0]['height']
    w = cfg['w']
    if cfg['crop'] == 'portrait':
        h = round(w * 16 / 9)
        cw = min(sw, round(sh * 9 / 16))
        vf = f'crop={cw}:{sh},scale={w}:{h}'
    elif cfg['crop'] == 'square':
        h = w
        s = min(sw, sh)
        vf = f'crop={s}:{s},scale={w}:{w}'
    elif cfg['crop'] == 'stack':
        # very wide clip: put its left and right thirds on top of each other, then cut to 9:16
        t = sw // 3
        h = round(w * 16 / 9)
        vf = f'split[a][b];[a]crop={t}:{sh}:0:0[l];[b]crop={t}:{sh}:{sw - t}:0[r];[l][r]vstack,scale={w}:-2,crop={w}:{h}:0:0'
    else:
        h = round(w * sh / sw)
        vf = f'scale={w}:{h}'
    vf += f",fps={cfg['fps']}"
    raw = subprocess.check_output(['ffmpeg', '-v', 'error', '-ss', str(cfg['start']), '-t', str(cfg['secs']), '-i', str(src), '-vf', vf, '-pix_fmt', 'rgb24', '-f', 'rawvideo', '-'])
    n = len(raw) // (w * h * 3)
    arr = np.frombuffer(raw, np.uint8)[: n * w * h * 3].reshape(n, h, w, 3)
    return arr


def key(rgb, cfg):
    x = rgb.astype(np.float32) / 255
    if cfg['key'] == 'green':
        r, g, b = x[..., 0], x[..., 1], x[..., 2]
        dom = g - np.maximum(r, b)
        a = 1 - np.clip((dom - .08) / .25, 0, 1)
        # take the green spill out of the petal edges
        g2 = np.minimum(g, np.maximum(r, b))
        col = np.stack([r, g2, b], -1)
    else:
        bp = cfg['bp']
        x = np.clip((x - bp) / (1 - bp), 0, 1)
        a = np.clip(x.max(-1) * cfg['gain'], 0, 1)
        col = np.clip(x / np.maximum(a[..., None], 1e-4), 0, 1)
    # soft round edge so a square burst never shows a hard border
    if cfg['crop'] == 'square':
        hh, ww = a.shape
        yy, xx = np.mgrid[0:hh, 0:ww]
        rr = np.hypot((xx - ww / 2) / (ww / 2), (yy - hh / 2) / (hh / 2))
        a = a * np.clip((1 - rr) / .3, 0, 1)
    return np.dstack([col * 255, a[..., None] * 255]).astype(np.uint8)


def main():
    report = {}
    for name, cfg in FX.items():
        if ONLY and name not in ONLY:
            continue
        if not (SRC / cfg['src']).exists():
            print('missing', name)
            continue
        arr = frames(cfg)
        d = OUT / name
        d.mkdir(parents=True, exist_ok=True)
        for old in d.glob('f_*.webp'):
            old.unlink()
        total = 0
        for i, fr in enumerate(arr, 1):
            img = Image.fromarray(key(fr, cfg), 'RGBA')
            p = d / f'f_{i:02d}.webp'
            img.save(p, 'WEBP', quality=55, method=6, alpha_quality=70)
            total += p.stat().st_size
        report[name] = dict(frames=len(arr), fps=cfg['fps'], kb=round(total / 1024), size=f'{arr.shape[2]}x{arr.shape[1]}')
        print(name, report[name], flush=True)
    (OUT / 'report.json').write_text(json.dumps(report, indent=1))


main()

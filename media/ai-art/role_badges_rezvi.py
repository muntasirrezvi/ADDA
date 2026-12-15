import numpy as np, cv2
from PIL import Image
from scipy import ndimage
U='/mnt/user-data/uploads'
OUT='/home/claude/adda-repo/app/assets/store'

def border_lab(mask):
    lab, n = ndimage.label(mask)
    keep = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))); keep.discard(0)
    return lab, n, keep

def cutout(rgb, kind, frame=False):
    f = rgb.astype(np.float32) / 255
    mn = rgb.min(axis=2).astype(int); mx = rgb.max(axis=2).astype(int)
    if kind == 'white':
        cand = (mn >= 232) & (mx - mn <= 24); dist = 1 - f.min(axis=2); ref = 1.0
    elif kind == 'black':
        cand = (mx <= 34); dist = f.max(axis=2); ref = 0.0
    else:  # checkerboard: light grey / white squares
        cand = (mn >= 170) & (mx - mn <= 26); dist = None; ref = None
    lab, n, keep = border_lab(cand)
    if frame:
        sizes = ndimage.sum(np.ones_like(mn), lab, range(1, n + 1))
        inner = [i for i in range(1, n + 1) if i not in keep]
        if inner: keep.add(max(inner, key=lambda i: sizes[i - 1]))
    bg = np.isin(lab, list(keep))
    bg = ndimage.binary_closing(bg, iterations=1) | bg
    a = np.ones(bg.shape, np.float32); a[bg] = 0
    near = ndimage.binary_dilation(bg, iterations=2); edge = near & ~bg
    if kind == 'checker':
        a[edge] = 0.6
        col = f
    else:
        a[edge] = np.clip(dist[edge] / 0.2, 0, 1) if kind == 'white' else np.clip(dist[edge] / 0.25, 0, 1)
        af = a[..., None]
        if kind == 'white':
            col = np.where(af > 0.02, np.clip((f - (1 - af)) / np.maximum(af, 1e-3), 0, 1), 0)
        else:
            col = np.where(af > 0.02, np.clip(f / np.maximum(af, 1e-3), 0, 1), 0)
        col = np.where((~near)[..., None], f, col)
    return np.dstack([col, a]), bg, lab, keep

def shine_frames(rgba, n=18, ms=90, hold=10):
    """the badge stays still; a soft light band sweeps across it, then rests (smooth loop)"""
    h, w = rgba.shape[:2]
    alpha = rgba[..., 3:4]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    diag = (xx + yy * 0.6) / (w + h * 0.6)
    out = []
    for i in range(n + hold):
        fr = rgba.copy()
        if i < n:
            c = -0.2 + 1.4 * i / (n - 1)
            band = np.exp(-((diag - c) / 0.06) ** 2) * 0.55
            lum = fr[..., :3].mean(axis=2, keepdims=True)
            boost = band[..., None] * (0.35 + 0.65 * lum)   # brighter on bright gold, gentle on dark parts
            fr[..., :3] = np.clip(fr[..., :3] + boost * alpha, 0, 1)
        out.append(Image.fromarray((fr * 255).astype(np.uint8), 'RGBA'))
    return out, ms

def crop_alpha(rgba, pad=4):
    ys, xs = np.nonzero(rgba[..., 3] > 0.05)
    return rgba[max(ys.min()-pad,0):ys.max()+pad+1, max(xs.min()-pad,0):xs.max()+pad+1]

def badge(pre, name, kind, height=150):
    rgb = np.asarray(Image.open(f'{U}/{pre}-image.jpg').convert('RGB'))
    rgba, *_ = cutout(rgb, kind)
    rgba = crop_alpha(rgba)
    im = Image.fromarray((rgba * 255).astype(np.uint8), 'RGBA')
    im = im.resize((round(im.width * height / im.height), height), Image.LANCZOS)
    arr = np.asarray(im).astype(np.float32) / 255
    fr, ms = shine_frames(arr)
    fr[0].save(f'{OUT}/badge_{name}.webp', 'WEBP', save_all=True, append_images=fr[1:], duration=ms, loop=0, quality=92, method=6)
    fr[0].save(f'/tmp/role2/badge_{name}.gif', save_all=True, append_images=fr[1:], duration=ms, loop=0, disposal=2)
    im.save(f'/tmp/role2/badge_{name}.png')
    print('badge', name, im.size)

def frame(pre, name):
    rgb = np.asarray(Image.open(f'{U}/{pre}-image.jpg').convert('RGB'))
    rgba, bg, lab, keep = cutout(rgb, 'white', frame=True)
    a0 = rgba[..., 3]
    lab2, n2 = ndimage.label(a0 < 0.3)
    edge = set(np.unique(np.concatenate([lab2[0], lab2[-1], lab2[:, 0], lab2[:, -1]])))
    sizes = ndimage.sum(np.ones_like(a0), lab2, range(1, n2 + 1))
    best = max((i for i in range(1, n2 + 1) if i not in edge), key=lambda i: sizes[i - 1])
    hy, hx = np.nonzero(lab2 == best)
    cx, cy = (hx.min() + hx.max()) / 2, (hy.min() + hy.max()) / 2
    hd = min(hx.max() - hx.min(), hy.max() - hy.min())
    ys, xs = np.nonzero(a0 > 0.05)
    half = int(np.ceil(max(cx - xs.min(), xs.max() - cx, cy - ys.min(), ys.max() - cy))) + 2
    im = Image.fromarray((rgba * 255).astype(np.uint8), 'RGBA')
    canvas = Image.new('RGBA', (2 * half, 2 * half), (0, 0, 0, 0))
    canvas.paste(im, (int(half - cx), int(half - cy)))
    canvas = canvas.resize((512, 512), Image.LANCZOS)
    canvas.save(f'{OUT}/frame_{name}.webp', 'WEBP', quality=92, method=6)
    canvas.save(f'/tmp/role2/frame_{name}.png')
    print('frame', name, 'hole', round(hd / (2 * half), 3), 'outer', round(2*half / hd, 2))

badge('ec6e2bde', 'moderator', 'black')
badge('98cc7209', 'superintendent', 'black')
badge('70d65f47', 'bd', 'checker')
frame('dd59caaa', 'moderator')
frame('87fed879', 'superintendent')
frame('b5acd9f3', 'bd')

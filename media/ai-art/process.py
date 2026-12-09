"""Turn finished AI art (public "art" bucket) into app assets.

- background: the art is drawn on pure black, so alpha comes from brightness (keeps glows soft) combined with a
  rembg cut-out (keeps dark solid parts), colour is un-premultiplied so edges don't look dirty.
- frames: the empty hole is found and cleared, then the image is scaled so the hole is exactly 50% of the width
  (the app draws these frames at 2x the avatar).
- crowns / gifts: cropped to the object and centred.
Writes assets/store/<id>.webp and assets/gifts/<id>.webp (512 px) plus a review sheet.
"""
import io, json, os, sys, urllib.request
import numpy as np
from PIL import Image, ImageFilter
from rembg import new_session, remove

OUT = sys.argv[1]
BASE = "https://ibdbpughjswrxwkqfufj.supabase.co/storage/v1/object/public/art/"
jobs = json.load(open(os.path.join(os.path.dirname(__file__), "jobs.json")))  # [{name, file, kind}]
os.makedirs(f"{OUT}/store", exist_ok=True); os.makedirs(f"{OUT}/gifts", exist_ok=True); os.makedirs(f"{OUT}/raw", exist_ok=True)
sess = new_session("isnet-general-use")
SIZE = 512


def cutout(img: Image.Image) -> Image.Image:
  rgb = np.asarray(img.convert("RGB")).astype(np.float32) / 255
  mx = rgb.max(axis=2)
  lum_a = np.clip((mx - 0.035) / 0.30, 0, 1) ** 0.85          # glow / bright parts
  m = np.asarray(remove(img.convert("RGB"), session=sess, only_mask=True)).astype(np.float32) / 255
  m = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32) / 255
  # solid parts from the mask, but never opaque black (the mask likes to fill holes and gaps with background)
  a = np.clip(np.maximum(lum_a, m * np.clip((mx - 0.02) / 0.06, 0, 1)), 0, 1)
  # un-premultiply against black where the alpha came from brightness
  fg = np.where(a[..., None] > 0.02, np.clip(rgb / np.maximum(a[..., None], 1e-3), 0, 1), 0)
  fg = np.where(m[..., None] > 0.5, rgb, fg)                   # inside solid objects keep the original colour
  out = np.dstack([fg, a])
  return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def hole(a: np.ndarray):
  """centre + radius of the empty hole of a frame (alpha array): the biggest see-through area that doesn't touch the edge"""
  from scipy import ndimage
  h, w = a.shape
  lab, n = ndimage.label(a < 0.3)
  edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])))
  sizes = ndimage.sum(np.ones_like(a), lab, range(1, n + 1))
  best = max((i for i in range(1, n + 1) if i not in edge), key=lambda i: sizes[i - 1])
  ys, xs = np.nonzero(lab == best)
  cx, cy = xs.mean(), ys.mean()
  # radius: distance from the centre to the hole's edge, a little inside so the ring isn't cut
  inside = ndimage.binary_fill_holes(lab == best)
  dist = ndimage.distance_transform_edt(inside)
  r = float(dist[int(cy), int(cx)])
  return cx, cy, max(r, float(np.sqrt(inside.sum() / np.pi)) * 0.92)


def frame(img: Image.Image) -> Image.Image:
  im = cutout(img)
  a = np.asarray(im)[..., 3].astype(np.float32) / 255
  cx, cy, r = hole(a)
  arr = np.asarray(im).copy()
  yy, xx = np.mgrid[0:arr.shape[0], 0:arr.shape[1]]
  d = np.hypot(xx - cx, yy - cy)
  fade = np.clip((d - (r - 3)) / 6, 0, 1)                      # clear the hole, soft inner edge
  arr[..., 3] = (arr[..., 3] * fade).astype(np.uint8)
  im = Image.fromarray(arr, "RGBA")
  scale = (SIZE * 0.25) / r                                     # hole radius -> 25% of the output width (app draws frames at 2x the avatar)
  big = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
  out = Image.new("RGBA", (SIZE, SIZE))
  out.alpha_composite(big, (int(SIZE / 2 - cx * scale), int(SIZE / 2 - cy * scale)))
  return out


def item(img: Image.Image, pad=1.06) -> Image.Image:
  im = cutout(img)
  bb = im.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox() or (0, 0, im.width, im.height)
  cx, cy = (bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2
  s = max(bb[2] - bb[0], bb[3] - bb[1]) * pad
  im = im.crop((int(cx - s / 2), int(cy - s / 2), int(cx + s / 2), int(cy + s / 2)))
  return im.resize((SIZE, SIZE), Image.LANCZOS)


done = []
for j in jobs:
  try:
    raw = urllib.request.urlopen(BASE + j["file"], timeout=60).read()
    open(f"{OUT}/raw/{j['file']}", "wb").write(raw)
    img = Image.open(io.BytesIO(raw))
    if j["kind"] == "f": out, folder = frame(img), "store"
    elif j["kind"] == "c": out, folder = item(img), "store"
    elif j["kind"] == "b":  # full-screen room background: keep the whole picture, 900 px wide
      os.makedirs(f"{OUT}/themes", exist_ok=True)
      img = img.convert("RGB"); out, folder = img.resize((900, round(img.height * 900 / img.width)), Image.LANCZOS), "themes"
    else: out, folder = item(img), "gifts"
    out.save(f"{OUT}/{folder}/{j['name']}.webp", "WEBP", quality=88, method=6)
    done.append((folder, j["name"]))
    print("ok", j["name"], flush=True)
  except Exception as e:
    print("fail", j["name"], e, flush=True)

# review sheet on a dark and a light background
cols, s = 8, 160
rows = (len(done) + cols - 1) // cols
for bg, nm in (((24, 18, 34, 255), "_sheet_dark.jpg"), ((236, 230, 240, 255), "_sheet_light.jpg")):
  W = Image.new("RGBA", (cols * s, max(rows, 1) * s), bg)
  for i, (folder, n) in enumerate(done):
    im = Image.open(f"{OUT}/{folder}/{n}.webp").convert("RGBA").resize((s - 8, s - 8), Image.LANCZOS)
    W.alpha_composite(im, ((i % cols) * s + 4, (i // cols) * s + 4))
  W.convert("RGB").save(f"{OUT}/{nm}", quality=88)

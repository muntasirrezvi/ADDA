"""Luxury Car game art: download the finished car pictures and 3D logos (public "art" bucket, names listed in
lux_cars.txt), cut them out of their black background and save them as app assets plus a review sheet.
  lux_car_<id>  -> assets/games/lux_car_<id>.webp   (cropped to the car, 512 px wide)
  lux_logo_<id> -> assets/games/lux_logo_<id>.webp  (square, 256 px)
"""
import io, os, sys, urllib.request
import numpy as np
from PIL import Image, ImageFilter
from rembg import new_session, remove

OUT = sys.argv[1]
BASE = "https://ibdbpughjswrxwkqfufj.supabase.co/storage/v1/object/public/art/"
files = [l.strip() for l in open(os.path.join(os.path.dirname(__file__), "lux_cars.txt")) if l.strip() and not l.startswith("#")]
os.makedirs(f"{OUT}/games", exist_ok=True)
os.makedirs(f"{OUT}/raw", exist_ok=True)
sess = new_session("isnet-general-use")


def cutout(img: Image.Image) -> Image.Image:
  rgb = np.asarray(img.convert("RGB")).astype(np.float32) / 255
  mx = rgb.max(axis=2)
  lum_a = np.clip((mx - 0.035) / 0.30, 0, 1) ** 0.85
  m = np.asarray(remove(img.convert("RGB"), session=sess, only_mask=True)).astype(np.float32) / 255
  m = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.0))).astype(np.float32) / 255
  # solid object from the mask (cars have dark tyres and windows), soft glow from brightness
  a = np.clip(np.maximum(m, lum_a * (m > 0.05)), 0, 1)
  out = np.dstack([rgb, a])
  return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def crop(im: Image.Image, pad: float) -> Image.Image:
  a = np.asarray(im)[..., 3]
  ys, xs = np.nonzero(a > 20)
  x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
  p = int(max(x1 - x0, y1 - y0) * pad)
  return im.crop((max(0, x0 - p), max(0, y0 - p), min(im.width, x1 + p), min(im.height, y1 + p)))


sheet = []
for f in files:
  name = f.rsplit("-", 1)[0]
  try:
    raw = urllib.request.urlopen(BASE + f, timeout=60).read()
  except Exception as e:
    print("miss", f, e)
    continue
  open(f"{OUT}/raw/{f}", "wb").write(raw)
  im = cutout(Image.open(io.BytesIO(raw)))
  if name.startswith("lux_car_"):
    im = crop(im, 0.02)
    w = 512
    im = im.resize((w, max(1, round(im.height * w / im.width))), Image.LANCZOS)
  else:
    im = crop(im, 0.03)
    side = max(im.width, im.height)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    im = sq.resize((256, 256), Image.LANCZOS)
  im.save(f"{OUT}/games/{name}.webp", "WEBP", quality=88, method=6)
  sheet.append(im)
  print("ok", name, im.size)

if sheet:
  cols, cell = 5, 256
  W = Image.new("RGB", (cols * cell, ((len(sheet) + cols - 1) // cols) * cell), (20, 70, 40))
  for i, im in enumerate(sheet):
    t = im.copy()
    t.thumbnail((cell - 8, cell - 8))
    W.paste(t, ((i % cols) * cell + (cell - t.width) // 2, (i // cols) * cell + (cell - t.height) // 2), t)
  W.save(f"{OUT}/_sheet.jpg", quality=88)

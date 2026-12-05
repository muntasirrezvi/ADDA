"""Download finished art (public "art" bucket) listed in fetch_list.txt; save originals + a contact sheet."""
import os, sys, urllib.request
from PIL import Image
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
BASE = "https://ibdbpughjswrxwkqfufj.supabase.co/storage/v1/object/public/art/"
names = [l.strip() for l in open(os.path.join(os.path.dirname(__file__), "fetch_list.txt")) if l.strip() and not l.startswith("#")]
ims = []
for n in names:
  try:
    d = urllib.request.urlopen(BASE + n, timeout=60).read()
    open(f"{OUT}/{n}", "wb").write(d)
    ims.append(Image.open(f"{OUT}/{n}").convert("RGB"))
    print("got", n, len(d))
  except Exception as e:
    print("miss", n, e)
if ims:
  cols = 3; s = 512
  W = Image.new("RGB", (cols * s, ((len(ims) + cols - 1) // cols) * s))
  for i, im in enumerate(ims):
    W.paste(im.resize((s, s)), ((i % cols) * s, (i // cols) * s))
  W.save(f"{OUT}/_sheet.jpg", quality=88)

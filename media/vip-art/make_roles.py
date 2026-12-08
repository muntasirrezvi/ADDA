"""Owner / Admin / Host room badges from Rezvi's tiger OWNER badge. Run: python3 make_roles.py <out_dir>"""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from make_svip import cut_bg, HEAVY

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
here = os.path.dirname(os.path.abspath(__file__))
src = Image.open(f"{here}/src_owner_badge.png").convert("RGB")


def word(img, text):
    im = img.copy()
    d = ImageDraw.Draw(im)
    # cover the old word with the black plaque (a soft vertical gradient)
    x0, y0, x1, y1 = 228, 792, 1030, 950
    for y in range(y0, y1):
        t = (y - y0) / (y1 - y0)
        c = int(14 + 16 * (1 - abs(t - .45) * 2))
        d.line([(x0, y), (x1, y)], fill=(c, c - 2, c - 5))
    W, H = im.size
    size = 190
    f = ImageFont.truetype(HEAVY, size)
    while d.textlength(text, font=f) > 740:
        size -= 6
        f = ImageFont.truetype(HEAVY, size)
    bb = d.textbbox((0, 0), text, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    pos = (629 - tw / 2 - bb[0], 871 - th / 2 - bb[1])
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).text(pos, text, font=f, fill=255)
    stroke = Image.new("L", (W, H), 0)
    ImageDraw.Draw(stroke).text(pos, text, font=f, fill=255, stroke_width=9, stroke_fill=255)
    grad = np.zeros((H, W, 3), np.uint8)
    top, mid, bot = np.array([255, 247, 200]), np.array([255, 206, 52]), np.array([200, 120, 14])
    for y in range(H):
        t = np.clip((y - pos[1] - bb[1]) / max(th, 1), 0, 1)
        grad[y] = top + (mid - top) * (t / .5) if t < .5 else mid + (bot - mid) * ((t - .5) / .5)
    out = im.convert("RGBA")
    out.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", (W, H), (0, 0, 0)).split(), stroke.filter(ImageFilter.GaussianBlur(8)))), (4, 6))
    out.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", (W, H), (110, 52, 8)).split(), stroke)))
    out.alpha_composite(Image.merge("RGBA", (*Image.fromarray(grad).split(), mask)))
    return out.convert("RGB")


def ribbon(img, hue):
    """recolour the red ribbon at the bottom"""
    hsv = np.asarray(img.convert("HSV")).copy()
    h = hsv[..., 0].astype(int) * 360 // 255
    red = ((h < 14) | (h > 335)) & (hsv[..., 1] > 90)
    red[:930] = False
    hsv[..., 0] = np.where(red, hue * 255 // 360, hsv[..., 0])
    return Image.fromarray(hsv, "HSV").convert("RGB")


os.makedirs(OUT, exist_ok=True)
for name, text, hue in [("owner", None, None), ("admin", "ADMIN", 280), ("host", "HOST", 205)]:
    im = src if text is None else ribbon(word(src, text), hue)
    im = cut_bg(im, lambda a: a.max(axis=2) < 26)
    im = im.crop(im.getbbox())
    im.resize((256, round(im.height * 256 / im.width)), Image.LANCZOS).save(f"{OUT}/role_{name}.webp", "WEBP", quality=92, method=6)
    print(name)

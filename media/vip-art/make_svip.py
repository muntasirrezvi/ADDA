"""Build the SVIP badge and entrance-banner series (levels 1..10) from Rezvi's SVIP 6 badge and SVIP 1 banner.
Each level gets its own colour (gold stays gold) and its own number. Run: python3 make_svip.py <out_dir>"""
import sys, colorsys
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
HEAVY = "/usr/share/fonts/truetype/google-fonts/ofl/archivoblack/ArchivoBlack-Regular.ttf"
SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"

# level -> (hue in degrees for the coloured parts, saturation x, value x)
LOOK = {
    1: (28, 1.0, 0.95),    # bronze
    2: (205, 1.0, 1.0),    # sky blue
    3: (275, 1.0, 1.0),    # violet
    4: (165, 1.0, 0.95),   # teal
    5: (228, 1.1, 1.0),    # royal blue
    6: (None, 1, 1),       # the original magenta/ruby
    7: (352, 1.15, 1.0),   # crimson
    8: (140, 1.0, 0.9),    # emerald
    9: (0, 0.0, 0.55),     # obsidian
    10: (195, 0.35, 1.25), # diamond ice
}


# banner colours per level (None = keep Rezvi's violet)
BANNER = {1: None, 2: (205, 1.0, 1.0), 3: (28, 1.0, 0.95), 4: (165, 1.0, 0.95), 5: (228, 1.1, 1.0), 6: (318, 1.05, 1.0),
          7: (352, 1.15, 1.0), 8: (140, 1.0, 0.9), 9: (0, 0.0, 0.55), 10: (195, 0.35, 1.25)}


def recolor_to(img, look):
    if look is None:
        return img
    LOOK[0] = look
    return recolor(img, 0)


def gold_mask(hsv):
    h, s, v = hsv[..., 0] * 360, hsv[..., 1], hsv[..., 2]
    return ((h >= 28) & (h <= 62) & (s > .25)) | (v > .93) & (s < .25)


def recolor(img, lv):
    hue, sx, vx = LOOK[lv]
    if hue is None:
        return img
    a = np.asarray(img.convert("RGBA")).astype(np.float32) / 255
    rgb = a[..., :3]
    hsv = np.asarray(Image.fromarray((rgb * 255).astype(np.uint8)).convert("HSV")).astype(np.float32) / 255
    keep = gold_mask(hsv) | (hsv[..., 1] < .18)
    h = np.where(keep, hsv[..., 0], hue / 360)
    s = np.where(keep, hsv[..., 1], np.clip(hsv[..., 1] * sx, 0, 1))
    v = np.where(keep, hsv[..., 2], np.clip(hsv[..., 2] * vx, 0, 1))
    out = np.stack([h, s, v], -1)
    rgb2 = np.asarray(Image.fromarray((out * 255).astype(np.uint8), "HSV").convert("RGB")).astype(np.float32) / 255
    res = np.dstack([rgb2, a[..., 3:]])
    return Image.fromarray((res * 255).astype(np.uint8), "RGBA")


def replace_number(img, box, text, font_path, size, center):
    """Paint out the old number inside box and draw a new gold number."""
    a = np.asarray(img.convert("RGBA"))
    rgb = a[..., :3].copy()
    x0, y0, x1, y1 = box
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV_FULL).astype(np.float32)
    region = np.zeros(rgb.shape[:2], bool)
    region[y0:y1, x0:x1] = True
    hh = hsv[..., 0] * 360 / 255
    gold = (hh > 20) & (hh < 70) & (hsv[..., 1] > 50) & (hsv[..., 2] > 120)
    dark = hsv[..., 2] < 90
    m = region & (gold | (dark & ndimage.binary_dilation(gold, iterations=6)))
    m = ndimage.binary_dilation(m, iterations=3) & region
    rgb = cv2.inpaint(rgb, m.astype(np.uint8) * 255, 7, cv2.INPAINT_TELEA)
    base = Image.fromarray(np.dstack([rgb, a[..., 3]]), "RGBA")
    # new number: brown outline, gold gradient fill, soft shadow
    f = ImageFont.truetype(font_path, size)
    W, H = base.size
    txt = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(txt)
    bb = d.textbbox((0, 0), text, font=f)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    pos = (center[0] - tw / 2 - bb[0], center[1] - th / 2 - bb[1])
    d.text(pos, text, font=f, fill=255)
    stroke = Image.new("L", (W, H), 0)
    ImageDraw.Draw(stroke).text(pos, text, font=f, fill=255, stroke_width=max(2, size // 14), stroke_fill=255)
    shadow = stroke.filter(ImageFilter.GaussianBlur(size / 18))
    grad = np.zeros((H, W, 3), np.uint8)
    for y in range(H):
        t = np.clip((y - (center[1] - th / 2)) / max(th, 1), 0, 1)
        top, mid, bot = np.array([255, 246, 196]), np.array([255, 205, 64]), np.array([214, 130, 24])
        c = top + (mid - top) * (t / .5) if t < .5 else mid + (bot - mid) * ((t - .5) / .5)
        grad[y] = c
    out = base.copy()
    out.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", (W, H), (40, 12, 0)).split(), shadow.point(lambda p: p * .7))), (2, 3))
    out.alpha_composite(Image.merge("RGBA", (*Image.new("RGB", (W, H), (92, 36, 6)).split(), stroke)))
    out.alpha_composite(Image.merge("RGBA", (*Image.fromarray(grad).split(), txt)))
    return out


def cut_bg(img, test):
    a = np.asarray(img.convert("RGB")).astype(int)
    lab, _ = ndimage.label(test(a))
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    alpha = np.where(np.isin(lab, list(edge)), 0, 255).astype(np.uint8)
    al = np.asarray(Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(1.2)))
    im = img.convert("RGBA")
    im.putalpha(Image.fromarray(np.minimum(al, alpha + al).astype(np.uint8)))
    return im


if __name__ == "__main__":
    import os
    os.makedirs(OUT, exist_ok=True)
    here = os.path.dirname(os.path.abspath(__file__))
    badge = cut_bg(Image.open(f"{here}/src_svip6_badge.png"), lambda a: a.max(axis=2) < 28)
    banner = cut_bg(Image.open(f"{here}/src_svip1_banner.jpeg"), lambda a: a.min(axis=2) > 232)
    for lv in range(1, 11):
        b = badge if lv == 6 else replace_number(badge, (150, 212, 232, 312), str(lv), HEAVY, 92 if lv < 10 else 70, (190, 262))
        b = recolor(b, lv)
        b = b.crop(b.getbbox())
        b.resize((256, round(b.height * 256 / b.width)), Image.LANCZOS).save(f"{OUT}/svip{lv}.webp", "WEBP", quality=92, method=6)
        n = banner if lv == 1 else replace_number(banner, (560, 228, 668, 376), str(lv), SERIF, 150 if lv < 10 else 112, (608 if lv < 10 else 600, 303))
        # the banner is violet already (that is SVIP 1); the others take the level colour, level 3 takes bronze
        n = recolor_to(n, BANNER[lv])
        n = n.crop(n.getbbox())
        n.resize((1024, round(n.height * 1024 / n.width)), Image.LANCZOS).save(f"{OUT}/svip{lv}_banner.webp", "WEBP", quality=90, method=6)
        print("level", lv, "done")

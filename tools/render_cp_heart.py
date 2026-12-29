# Renders the glossy 3D heart between CP seats: python3 tools/render_cp_heart.py
import numpy as np
from PIL import Image, ImageFilter

N = 640  # supersampled, saved at 256

def f(x, y, z):
    a = x * x + 2.25 * z * z + y * y - 1
    return a ** 3 - x * x * y ** 3 - 0.1125 * z * z * y ** 3

xs = np.linspace(-1.28, 1.28, N)
X, Y = np.meshgrid(xs, -xs + 0.08)
hit = np.zeros((N, N), bool)
Z = np.zeros((N, N))
prev = 1.0
for z in np.linspace(1.0, -0.05, 220):
    new = (~hit) & (f(X, Y, z) <= 0)
    Z[new] = z
    hit |= new
lo, hi = Z.copy(), Z + 1.05 / 219
for _ in range(24):
    mid = (lo + hi) / 2
    inside = f(X, Y, mid) <= 0
    lo, hi = np.where(inside, mid, lo), np.where(inside, hi, mid)
Z = lo
e = 1e-4
n = np.stack([f(X + e, Y, Z) - f(X - e, Y, Z), f(X, Y + e, Z) - f(X, Y - e, Z), f(X, Y, Z + e) - f(X, Y, Z - e)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12

def unit(v):
    v = np.array(v, float)
    return v / np.linalg.norm(v)

view = np.array([0, 0, 1.0])
key, fill = unit([-0.55, 0.65, 0.6]), unit([0.8, -0.3, 0.35])
d1 = np.clip(n @ key, 0, 1)
d2 = np.clip(n @ fill, 0, 1)
r = 2 * n[..., 2:3] * n - view
spec = np.clip(r @ key, 0, 1) ** 38
window = np.exp(-(((r[..., 0] + 0.42) / 0.2) ** 2 + ((r[..., 1] - 0.5) / 0.14) ** 2))
rim = (1 - np.clip(n[..., 2], 0, 1)) ** 2.6
t = np.clip((Y + 1) / 2.1, 0, 1)[..., None]
base = np.array([0.80, 0.02, 0.20]) * (1 - t) + np.array([1.0, 0.16, 0.40]) * t
col = base * (0.30 + 0.78 * d1[..., None])
col += np.array([0.55, 0.05, 0.35]) * d2[..., None] * 0.45
col += np.array([1.0, 0.55, 0.85]) * rim[..., None] * 0.75
col += np.array([1.0, 0.92, 0.95]) * (spec * 0.85 + window * 0.8)[..., None]
col = np.clip(col, 0, 1)
a = hit.astype(float)
heart = Image.fromarray((np.dstack([col, a]) * 255).astype(np.uint8), 'RGBA')

# a warm glow around it
mask = Image.fromarray((a * 255).astype(np.uint8))
glow = Image.new('RGBA', (N, N), (255, 70, 140, 0))
glow.putalpha(mask.filter(ImageFilter.GaussianBlur(24)).point(lambda v: int(v * 0.75)))
glow.alpha_composite(heart)
glow.resize((256, 256), Image.LANCZOS).save('app/assets/ui/x-cpheart3d.webp', quality=94, method=6)

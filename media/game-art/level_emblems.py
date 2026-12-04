"""Level badge emblems, one per 10 levels (the number and stars for each level are drawn by the app).

    OUT=out SIZE=320 python3 level_emblems.py            # all ten
    OUT=out SIZE=320 python3 level_emblems.py 3 9         # just tiers 3 and 9
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from lib import cyl, sphere, bev, cone, cube
from studio import studio, pbr, M, shoot, micro_bump
from gifts2 import gem, heart
from assets import star_mesh

X90 = (math.radians(90), 0, 0)  # turn a z-up disc to face the camera (-y)


def enamel(col):
    return micro_bump(pbr('en%d%d%d' % tuple(int(c * 99) for c in col), col, rough=0.12, coat=1.0), 300, 0.02)


def disc(r, depth, y, m, verts=96):
    d = cyl(r, depth, (0, y, 0), verts, m, X90)
    bev(d, min(0.04, depth * 0.4), 3)
    return d


def wings(m, span=1.0, n=6):
    """feathered wings on both sides, longest feather on top"""
    for s_ in (-1, 1):
        for i in range(n):
            t = i / max(1, n - 1)
            ang = math.radians(38 - 70 * t)                 # top feathers point up and out, lower ones down
            ln = (0.75 + 0.55 * span) * (1.0 - 0.45 * t)
            dx, dz = math.cos(ang), math.sin(ang)
            ox, oz = s_ * 0.8, 0.25 - 0.55 * t
            f = sphere(0.5, (0, 0, 0), 32, 16, m)
            f.scale = (ln, 0.06, 0.2 + 0.06 * (1 - t))
            f.location = (ox + s_ * dx * ln * 0.5, 0.12 + 0.01 * i, oz + dz * ln * 0.5)
            f.rotation_euler = (0, -s_ * ang, 0)


def small_crown(k, z=1.18, s=0.42):
    ruby = k.gem((0.75, 0.02, 0.06))
    band = cyl(0.55 * s, 0.32 * s, (0, 0, z), 64, k.gold)
    bev(band, 0.02, 2)
    for i in range(5):
        x = (-2 + i) * 0.24 * s
        h = (0.55 if i % 2 == 0 else 0.4) * s
        c = cone(0.1 * s, 0.0, h, (x, -0.45 * s, z + 0.16 * s + h / 2), m=k.gold)
        sphere(0.06 * s, (x, -0.45 * s, z + 0.16 * s + h), 16, 8, k.gold)
    gem(ruby, 0.1 * s, (0, -0.58 * s, z), X90)


def leaf_symbol(m):
    stem = cyl(0.04, 0.7, (0, -0.3, -0.15), 16, m)
    for sx, a in ((-1, 0.7), (1, -0.7)):
        l = sphere(0.3, (sx * 0.22, -0.3, 0.18), 32, 16, m)
        l.scale = (1.0, 0.22, 0.5)
        l.rotation_euler = (0, a, 0)
    top = sphere(0.2, (0, -0.3, 0.32), 32, 16, m)
    top.scale = (0.5, 0.22, 1.0)


def shield_symbol(m, s=0.5):
    import bmesh
    pts = []
    n = 32
    for i in range(n + 1):
        t = i / n
        pts.append((math.sin(math.pi * t) * (1.0 if t < 0.5 else 1.0 - 0.15 * (t - 0.5)), 1.0 - 2.4 * t ** 1.6))
    me = bpy.data.meshes.new('sh')
    bm = bmesh.new()
    ring = [bm.verts.new((px * s, 0, pz * s + 0.1)) for px, pz in pts]
    ring += [bm.verts.new((-px * s, 0, pz * s + 0.1)) for px, pz in reversed(pts[1:-1])]
    f = bm.faces.new(ring)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in r['geom']:
        if isinstance(v, bmesh.types.BMVert):
            v.co.y -= 0.12
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new('sh', me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m)
    o.location.y = -0.28
    bev(o, 0.02, 2)
    return o


def star_symbol(m, r=0.55, y=-0.32):
    s = star_mesh(m, 0.14)
    s.rotation_euler = X90
    s.scale = (r, r, 1)
    s.location = (0, y, 0)
    bev(s, 0.02, 2)
    return s


def medal(k, ring_m, face_col, rim_gems=None):
    disc(1.0, 0.22, 0.0, ring_m)
    disc(0.84, 0.26, -0.03, enamel(face_col))
    # thin inner rim
    from lib import torus
    torus(0.86, 0.035, (0, -0.16, 0), ring_m, X90)
    if rim_gems:
        for i in range(12):
            a = 2 * math.pi * i / 12
            gem(rim_gems, 0.06, (0.93 * math.cos(a), -0.14, 0.93 * math.sin(a)), X90)


def foil(k):
    disc(0.5, 0.04, -0.18, k.chrome, 64)


def tier(n):
    k = M()
    copper = pbr('copper', (0.95, 0.55, 0.38), rough=0.22, metal=1.0)
    if n == 0:     # Sprout
        medal(k, k.silver, (0.03, 0.32, 0.18))
        leaf_symbol(pbr('leafm', (0.25, 0.85, 0.35), rough=0.3, coat=0.6))
    elif n == 1:   # Bronze
        medal(k, copper, (0.28, 0.1, 0.04))
        shield_symbol(copper)
    elif n == 2:   # Silver
        medal(k, k.silver, (0.03, 0.07, 0.25))
        shield_symbol(k.silver)
        star_symbol(k.gold, 0.22, -0.42)
    elif n == 3:   # Gold
        medal(k, k.gold, (0.45, 0.02, 0.04))
        star_symbol(k.gold)
    elif n == 4:   # Sapphire
        medal(k, k.silver, (0.02, 0.1, 0.45))
        foil(k)
        gem(k.gem((0.05, 0.2, 0.95)), 0.42, (0, -0.32, 0), X90)
        wings(k.silver, 0.6, 5)
    elif n == 5:   # Amethyst
        medal(k, k.rose_gold, (0.18, 0.03, 0.35))
        foil(k)
        gem(k.gem((0.5, 0.1, 0.9)), 0.42, (0, -0.32, 0), X90)
        wings(k.rose_gold, 0.8, 6)
    elif n == 6:   # Ruby
        medal(k, k.gold, (0.03, 0.01, 0.02))
        foil(k)
        gem(k.gem((0.85, 0.02, 0.1)), 0.44, (0, -0.32, 0), X90)
        wings(k.gold, 0.9, 6)
    elif n == 7:   # Emerald
        medal(k, k.gold, (0.01, 0.15, 0.08), k.diamond)
        foil(k)
        gem(k.gem((0.02, 0.65, 0.25)), 0.44, (0, -0.32, 0), X90)
        wings(k.gold, 1.0, 7)
        small_crown(k)
    elif n == 8:   # Royal
        medal(k, k.gold, (0.15, 0.01, 0.25), k.gem((0.85, 0.02, 0.1)))
        star_symbol(k.gold, 0.5)
        gem(k.diamond, 0.16, (0, -0.48, 0), X90)
        wings(k.gold, 1.2, 8)
        small_crown(k, 1.2, 0.6)
    else:          # Legend
        medal(k, k.gold, (0.02, 0.03, 0.14), k.diamond)
        star_symbol(k.diamond, 0.6)
        for i in range(16):
            a = 2 * math.pi * i / 16
            c = cone(0.07, 0.0, 0.32, (1.18 * math.cos(a), 0.05, 1.18 * math.sin(a)), m=k.gold)
            c.rotation_euler = (0, math.pi / 2 - a, 0)
        wings(k.gold, 1.4, 9)
        small_crown(k, 1.3, 0.7)


def run(n):
    studio(int(os.environ.get('SIZE', '320')))
    tier(n)
    shoot('level_tier_%d' % n, 0, 6, pad=0.92)


if __name__ == '__main__' and not os.environ.get('MEDALS'):
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    for n in ([int(a) for a in args] or range(10)):
        run(n)


def medal_base(stars):
    """Empty medal (the app puts the medal's picture in the middle): bronze, silver or gold by stars."""
    k = M()
    copper = pbr('copper', (0.95, 0.55, 0.38), rough=0.22, metal=1.0)
    ring = {1: copper, 2: k.silver, 3: k.gold}[stars]
    face = {1: (0.2, 0.06, 0.02), 2: (0.03, 0.06, 0.2), 3: (0.25, 0.02, 0.12)}[stars]
    medal(k, ring, face, k.diamond if stars == 3 else None)
    wings(ring, 0.5 + 0.35 * stars, 4 + stars)
    if stars >= 2:
        small_crown(k, 1.18, 0.45 if stars == 2 else 0.6)


if __name__ == '__main__' and os.environ.get('MEDALS'):
    for s_ in (1, 2, 3):
        studio(int(os.environ.get('SIZE', '320')))
        medal_base(s_)
        shoot('medal_base_%d' % s_, 0, 6, pad=0.92)

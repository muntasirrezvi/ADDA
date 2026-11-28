"""Photo-real gift art for Adda (second generation, "luxury studio" look).

    OUT=out SAMPLES=96 python3 gifts2.py crown ring car ...   # renders out/gift_<id>.png
    OUT=out python3 gifts2.py all
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Euler, Matrix
from lib import (link, smooth, give, sphere, ico, cyl, cone, cube, torus, bev, subsurf, apply_all, text, revolve,
                 join, group)
from assets import brilliant, star_mesh, leaf, stem
from studio import studio, pbr, M, shoot, grad, micro_bump, noise_rough

G = {}
VIEW = {}


def gift(view=(-18, 14), **kw):
    def deco(fn):
        G[fn.__name__] = fn
        VIEW[fn.__name__] = (view, kw)
        return fn
    return deco


def place(o, loc=None, rot=None, scale=None):
    if loc is not None:
        o.location = loc
    if rot is not None:
        o.rotation_euler = rot
    if scale is not None:
        o.scale = scale if isinstance(scale, (tuple, list)) else (scale, scale, scale)
    return o


def gem(m, size, loc, rot=(0, 0, 0), n=16):
    g = brilliant(m, n)
    g.scale = (size, size, size)
    g.location = loc
    g.rotation_euler = rot
    return g


def cabochon(m, r, loc, normal=(0, -1, 0)):
    o = sphere(r, loc, seg=32, rings=16, m=m)
    o.scale = (1, 1, 0.55)
    o.rotation_euler = Vector(normal).to_track_quat('Z', 'Y').to_euler()
    return o


def ring_of(n, R, z, fn):
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        out.append(fn(a, Vector((R * math.cos(a), R * math.sin(a), z))))
    return out


def curve_tube(points, r, m, res=24, closed=False):
    cu = bpy.data.curves.new('c', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = r
    cu.bevel_resolution = 6
    cu.resolution_u = res
    sp = cu.splines.new('BEZIER')
    sp.bezier_points.add(len(points) - 1)
    for bp, p in zip(sp.bezier_points, points):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = 'AUTO'
    sp.use_cyclic_u = closed
    o = link(bpy.data.objects.new('tube', cu))
    cu.materials.append(m)
    return o


def heart_shape(n=64):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17, y / 17))
    return pts


def extrude_shape(pts, depth, m, bevel_w=0.04, name='shape', puff=0.0):
    """Closed 2D outline in XZ → solid with rounded edges (front faces -Y)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    vs = [bm.verts.new((x, 0, y)) for x, y in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in r['geom']:
        if isinstance(v, bmesh.types.BMVert):
            v.co.y += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = link(bpy.data.objects.new(name, me))
    o.location.y = -depth / 2
    if bevel_w:
        md = bev(o, bevel_w, 6)
        md.limit_method = 'NONE'
        md.harden_normals = False
    if puff:
        subsurf(o, 2)
    smooth(o)
    give(o, m)
    return o


def heart(size, depth, m, loc=(0, 0, 0), rot=(0, 0, 0), bevel_w=None):
    o = extrude_shape([(x * size, y * size) for x, y in heart_shape()], depth, m, bevel_w if bevel_w is not None else depth * 0.45, 'heart')
    o.location = Vector(loc) + Vector((0, 0, 0))
    o.rotation_euler = rot
    return o


def sparkle_points(objs_m, n, R, z, size, rnd=None):
    rnd = rnd or random.Random(1)
    for i in range(n):
        a = rnd.random() * 2 * math.pi
        ico(size * (0.5 + rnd.random()), (R * math.cos(a), R * math.sin(a), z + rnd.uniform(-0.2, 0.2)), 2, objs_m)


# ================================================================== CROWNS & ROYAL
@gift(view=(-14, 16))
def crown():
    k = M()
    ruby, sapph, emer = k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75)), k.gem((0.02, 0.55, 0.2))
    # circlet with raised rims
    revolve([(1.0, 0.0), (1.06, 0.02), (1.08, 0.1), (1.04, 0.14), (1.05, 0.5), (1.09, 0.55), (1.08, 0.64), (1.0, 0.66), (0.96, 0.6), (0.96, 0.05)], k.gold, 128)
    # velvet cap
    cap = sphere(0.98, (0, 0, 0.62), 64, 32, k.red_velvet)
    cap.scale = (1, 1, 0.78)
    revolve([(0.0, 0.0), (0.98, 0.0), (0.98, 0.04), (0.0, 0.04)], k.white_lacquer, 96).location.z = 0.6  # ermine-ish rim hidden
    # band jewels
    cols = [ruby, sapph, emer, sapph]
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        p = Vector((1.075 * math.cos(a), 1.075 * math.sin(a), 0.33))
        cabochon(cols[i % 4], 0.11 if i % 2 == 0 else 0.08, p, (math.cos(a), math.sin(a), 0))
        for s in (-1, 1):
            b = a + s * 0.17
            sphere(0.035, (1.09 * math.cos(b), 1.09 * math.sin(b), 0.33), 16, 8, k.pearl)
    # cross-fleury points and fleur shapes on the rim
    for i in range(4):
        a = 2 * math.pi * i / 4
        p = Vector((1.02 * math.cos(a), 1.02 * math.sin(a), 0.66))
        d = Vector((math.cos(a), math.sin(a), 0))
        cr = cube((0.08, 0.34, 0.08), m=k.gold, bevel=0.02)
        cr.location = p + Vector((0, 0, 0.22)); cr.rotation_euler = (0, 0, a)
        cr2 = cube((0.08, 0.08, 0.36), m=k.gold, bevel=0.02)
        cr2.location = p + Vector((0, 0, 0.22)); cr2.rotation_euler = (0, 0, a)
        gem(ruby if i % 2 else sapph, 0.07, p + d * 0.05 + Vector((0, 0, 0.22)), (math.pi / 2, 0, a + math.pi / 2))
        b = a + math.pi / 4
        fl = Vector((1.02 * math.cos(b), 1.02 * math.sin(b), 0.66))
        sphere(0.07, fl + Vector((0, 0, 0.1)), 24, 12, k.gold)
        cone(0.06, 0.0, 0.22, fl + Vector((0, 0, 0.24)), m=k.gold)
        sphere(0.045, fl + Vector((0, 0, 0.37)), 16, 8, k.pearl)
    # two arches with pearls
    for i in range(2):
        a = math.pi / 2 * i
        pts = []
        for j in range(25):
            t = math.pi * j / 24
            r = 1.0 * math.cos(t)
            pts.append(Vector((r * math.cos(a), r * math.sin(a), 0.68 + 0.82 * math.sin(t) ** 0.85)))
        curve_tube(pts, 0.05, k.gold, 48)
        for j in range(1, 24, 2):
            t = math.pi * j / 24
            r = 1.0 * math.cos(t)
            n = Vector((r * math.cos(a), r * math.sin(a), 0.68 + 0.82 * math.sin(t) ** 0.85))
            sphere(0.04, n + n.normalized() * 0.0, 12, 8, k.pearl)
    # monde and cross
    sphere(0.17, (0, 0, 1.62), 48, 24, k.gold)
    revolve([(0.172, -0.012), (0.18, 0), (0.172, 0.012)], k.gold, 64).location.z = 1.62
    cube((0.06, 0.06, 0.38), (0, 0, 1.92), k.gold, 0.015)
    cube((0.26, 0.06, 0.06), (0, 0, 1.98), k.gold, 0.015)
    gem(k.diamond, 0.06, (0, -0.04, 1.98), (math.pi / 2, 0, 0))


@gift(view=(-20, 22))
def ring():
    k = M()
    # platinum band with cathedral shoulders
    b = torus(0.9, 0.09, (0, 0, 0), k.silver, rot=(math.pi / 2, 0, 0), maj=128, mino=32)
    b.scale = (1, 1.3, 1)
    for s in (-1, 1):
        cone(0.12, 0.05, 0.34, (s * 0.16, 0, 0.98), m=k.silver, rot=(0, s * 0.5, 0))
    # four-prong setting and big brilliant
    for i in range(6):
        a = 2 * math.pi * i / 6
        curve_tube([Vector((0.1 * math.cos(a), 0.1 * math.sin(a), 0.9)), Vector((0.26 * math.cos(a), 0.26 * math.sin(a), 1.18)),
                    Vector((0.29 * math.cos(a), 0.29 * math.sin(a), 1.36))], 0.022, k.silver)
    gem(k.diamond, 0.42, (0, 0, 1.3), (0, 0, 0), 24)
    # pave halo
    for i in range(18):
        a = 2 * math.pi * i / 18
        gem(k.diamond, 0.05, (0.36 * math.cos(a), 0.36 * math.sin(a), 1.12), (0, 0, a))
    torus(0.36, 0.025, (0, 0, 1.1), k.silver)


@gift(view=(-24, 18))
def vip_crown():
    k = M()
    sap = k.gem((0.12, 0.02, 0.55))
    # tall imperial crown in dark gold with purple stones and VIP plate
    dg = noise_rough(pbr('dgold', (0.9, 0.6, 0.22), rough=0.18, metal=1.0), 0.12, 0.24)
    revolve([(0.9, 0.0), (1.0, 0.03), (1.0, 0.55), (0.94, 0.6), (0.9, 0.55)], dg, 128)
    for i in range(10):
        a = 2 * math.pi * i / 10
        h = 1.2 if i % 2 == 0 else 0.85
        p = Vector((0.97 * math.cos(a), 0.97 * math.sin(a), 0.55))
        sp = cone(0.15, 0.02, h, p + Vector((0, 0, h / 2)), m=dg, verts=4)
        sp.rotation_euler = (0, 0, a + math.pi / 4)
        sp.scale = (1, 0.35, 1)
        sphere(0.07, p + Vector((0, 0, h + 0.03)), 24, 12, k.pearl if i % 2 else k.diamond)
    for i in range(10):
        a = 2 * math.pi * i / 10 + math.pi / 10
        cabochon(sap, 0.1, Vector((1.0 * math.cos(a), 1.0 * math.sin(a), 0.28)), (math.cos(a), math.sin(a), 0))
    cap = sphere(0.9, (0, 0, 0.55), 64, 32, k.purple_velvet)
    cap.scale = (1, 1, 0.7)
    t = text('VIP', 0.42, 0.06, 0.015, k.gold, (0, -1.03, 0.28), (math.pi / 2, 0, 0))
    gem(k.diamond, 0.12, (0, 0, 1.22))


@gift(view=(-28, 12))
def throne():
    k = M()
    # seat, back with arched top, arm rests, gold frame + red velvet cushions
    frame = k.gold
    cube((1.5, 1.3, 0.22), (0, 0, 0.75), frame, 0.05)
    cube((1.36, 1.16, 0.18), (0, -0.02, 0.92), k.red_velvet, 0.08)
    for x in (-0.68, 0.68):
        for y in (-0.55, 0.55):
            leg = revolve([(0.0, 0), (0.1, 0), (0.13, 0.1), (0.08, 0.25), (0.11, 0.45), (0.07, 0.65), (0.0, 0.65)], frame, 48)
            leg.location = (x, y, 0.0)
    # back
    back = extrude_shape([(-0.72, 0), (0.72, 0), (0.72, 1.3), (0.5, 1.6), (0.2, 1.75), (0, 1.95), (-0.2, 1.75), (-0.5, 1.6), (-0.72, 1.3)], 0.18, frame, 0.04, 'back')
    back.location = (0, 0.58, 0.85)
    cush = extrude_shape([(-0.58, 0.1), (0.58, 0.1), (0.58, 1.25), (0.4, 1.48), (0, 1.66), (-0.4, 1.48), (-0.58, 1.25)], 0.08, k.red_velvet, 0.035, 'cush')
    cush.location = (0, 0.47, 0.85)
    for i in range(7):
        a = math.pi * (0.12 + 0.76 * i / 6)
        sphere(0.05, (0.9 * math.cos(a) * 0.62, 0.42, 0.85 + 0.15 + 1.3 * math.sin(a) * 0.95), 16, 8, k.diamond if i % 2 else k.pearl)
    gem(k.gem((0.7, 0.02, 0.05)), 0.12, (0, 0.38, 2.55 - 0.0 - 0.0), (math.pi / 2, 0, 0))
    # arm rests with lion-ball ends
    for s in (-1, 1):
        cube((0.16, 1.1, 0.12), (s * 0.78, 0, 1.22), frame, 0.04)
        cube((0.1, 0.1, 0.4), (s * 0.78, -0.5, 1.0), frame, 0.03)
        sphere(0.12, (s * 0.78, -0.58, 1.3), 32, 16, frame)
    # crown ornament on top
    sphere(0.12, (0, 0.58, 2.88), 32, 16, frame)
    for i in range(5):
        a = math.pi * i / 4
        cone(0.04, 0.0, 0.2, (0.16 * math.cos(a), 0.58, 2.95 + 0.0 + 0.05 * math.sin(a)), m=frame)


@gift(view=(-14, 18))
def vip_sceptre():
    k = M()
    shaft = revolve([(0, -2.2), (0.09, -2.2), (0.13, -2.1), (0.07, -1.9), (0.07, -0.4), (0.12, -0.3), (0.06, -0.15), (0.12, 0), (0.0, 0.05)], k.gold, 64)
    for z in (-1.6, -1.1, -0.65):
        torus(0.085, 0.03, (0, 0, z), k.gold)
        for i in range(6):
            a = 2 * math.pi * i / 6
            gem(k.gem((0.6, 0.02, 0.4)), 0.035, (0.1 * math.cos(a), 0.1 * math.sin(a), z), (0, math.pi / 2, a))
    # orb cage
    for i in range(6):
        a = math.pi * i / 6
        pts = [Vector((0.38 * math.cos(t) * math.cos(a), 0.38 * math.cos(t) * math.sin(a), 0.42 + 0.38 * math.sin(t))) for t in [math.pi * (j / 16 - 0.5) for j in range(17)]]
        curve_tube(pts, 0.022, k.gold)
    gem(k.gem((0.45, 0.02, 0.75)), 0.4, (0, 0, 0.42), (0, 0, 0.3), 24)
    sphere(0.1, (0, 0, 0.86), 32, 16, k.gold)
    cube((0.05, 0.05, 0.3), (0, 0, 1.06), k.gold, 0.012)
    cube((0.2, 0.05, 0.05), (0, 0, 1.1), k.gold, 0.012)


# ================================================================== JEWELLERY & LUXURY
@gift(view=(-10, 28))
def diamond():
    k = M()
    blue = pbr('blue_dia', (0.25, 0.55, 1.0), rough=0.0, trans=1.0, ior=2.42, disp=0.08)
    gem(blue, 1.0, (0, 0, 0.6), (0.35, 0.0, 0.4), 32)
    # velvet pillow under it
    p = sphere(1.2, (0, 0, -0.35), 64, 32, k.purple_velvet)
    p.scale = (1.25, 1.1, 0.32)
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        sphere(0.08, (1.4 * math.cos(a), 1.25 * math.sin(a), -0.3), 16, 8, k.gold)


@gift(view=(-24, 20))
def gold_bars():
    k = M()
    bar = lambda loc, rot=0: place(cube((1.2, 0.56, 0.26), m=k.gold, bevel=0.06), loc, (0, 0, rot))
    for i, (x, y) in enumerate([(-0.62, -0.3), (0.62, -0.3), (-0.62, 0.32), (0.62, 0.32)]):
        b = bar((x, y, 0.13))
        b.scale = (1, 1, 1)
    for i, (x, y) in enumerate([(-0.0, -0.0), (0.0, 0.6)]):
        bar((x, y - 0.3, 0.4))
    bar((0, 0, 0.67), 0.08)
    for b, z in ((( 0, -0.3, 0.4)), 0.53), (((0, 0.3, 0.4)), 0.53), (((0, 0, 0.67)), 0.8):
        t = text('999.9', 0.13, 0.008, 0.002, k.gold_satin, (b[0], b[1], z + 0.002), (0, 0, 0))
    # coins spilled around
    coin_m = k.gold
    rnd = random.Random(4)
    for i in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(1.05, 1.5)
        c = cyl(0.18, 0.04, (r * math.cos(a), r * math.sin(a) * 0.8, 0.03 + rnd.uniform(0, 0.05)), 48, coin_m, (rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 0))
        bev(c, 0.012, 3)


@gift(view=(-24, 18))
def treasure():
    k = M()
    wood = micro_bump(pbr('wood', (0.18, 0.07, 0.025), rough=0.42, coat=0.6), 40, 0.25)
    cube((2.0, 1.25, 0.95), (0, 0, 0.48), wood, 0.05)
    # lid open
    lid = revolve([(0, -0.0), (0.62, 0.0), (0.62, 0.02), (0, 0.02)], wood, 64)
    bpy.data.objects.remove(lid)
    lid = cyl(0.62, 2.0, (0, 0, 0), 64, wood, (0, math.pi / 2, 0))
    lid.scale = (1, 1, 1)
    bpy.ops.object.select_all(action='DESELECT')
    lid.location = (0, 0.62 + 0.3, 1.38)
    lid.rotation_euler = (math.radians(-70), math.pi / 2, 0)
    # gold straps
    for x in (-0.75, 0, 0.75):
        cube((0.12, 1.3, 1.0), (x, 0, 0.48), k.gold, 0.02)
    cube((2.06, 0.1, 0.12), (0, -0.62, 0.92), k.gold, 0.02)
    cube((0.24, 0.08, 0.3), (0, -0.66, 0.7), k.gold, 0.03)
    # heap of coins, gems and pearls spilling over
    rnd = random.Random(7)
    for i in range(140):
        x, y = rnd.uniform(-0.9, 0.9), rnd.uniform(-0.5, 0.5)
        z = 0.95 + 0.35 * (1 - (x / 0.95) ** 2) * (1 - (y / 0.6) ** 2) + rnd.uniform(-0.05, 0.05)
        c = cyl(0.12, 0.025, (x, y, z), 32, k.gold, (rnd.uniform(-0.8, 0.8), rnd.uniform(-0.8, 0.8), 0))
    for i in range(12):
        x, y = rnd.uniform(-0.8, 0.8), rnd.uniform(-0.4, 0.4)
        z = 1.05 + 0.3 * (1 - (x / 0.95) ** 2) * (1 - (y / 0.6) ** 2)
        gem(rnd.choice([k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75)), k.gem((0.02, 0.55, 0.2)), k.diamond]), rnd.uniform(0.07, 0.12), (x, y, z), (rnd.random(), rnd.random(), 0))
    for i in range(10):
        a = rnd.uniform(0, 2 * math.pi)
        c = cyl(0.12, 0.025, (rnd.uniform(-1.4, 1.4), rnd.uniform(-1.0, -0.7), 0.02), 32, k.gold, (rnd.uniform(-0.2, 0.2), 0, 0))
    curve_tube([Vector((0.95, -0.62, 0.95)), Vector((1.08, -0.7, 0.6)), Vector((1.15, -0.85, 0.12))], 0.0, k.pearl)
    for j in range(9):
        sphere(0.05, (0.95 + 0.025 * j, -0.62 - 0.025 * j, 0.95 - 0.1 * j), 16, 8, k.pearl)


@gift(view=(-30, 24))
def watch():
    k = M()
    # case, bezel, dial with indices, hands, crown, crystal, link bracelet
    revolve([(0, -0.08), (0.92, -0.08), (1.0, -0.02), (1.0, 0.1), (0.95, 0.16), (0.0, 0.16)], k.gold, 128)
    bz = revolve([(0.82, 0.16), (0.98, 0.16), (0.96, 0.24), (0.84, 0.26)], k.gold, 120)
    for i in range(60):
        a = 2 * math.pi * i / 60
        cube((0.012, 0.06, 0.02), (0.9 * math.cos(a), 0.9 * math.sin(a), 0.255), k.gold_satin, rot=(0, 0, a + math.pi / 2))
    dial = pbr('dial', (0.02, 0.1, 0.22), rough=0.25, metal=0.6)
    micro_bump(dial, 120, 0.08, 'voronoi')
    cyl(0.82, 0.02, (0, 0, 0.17), 96, dial)
    for i in range(12):
        a = math.pi / 2 - 2 * math.pi * i / 12
        if i in (0, 3, 6, 9):
            cube((0.06, 0.16, 0.025), (0.68 * math.cos(a), 0.68 * math.sin(a), 0.19), k.gold, 0.008, rot=(0, 0, a + math.pi / 2))
        else:
            gem(k.diamond, 0.035, (0.7 * math.cos(a), 0.7 * math.sin(a), 0.19))
    h1 = cube((0.05, 0.42, 0.012), (0.12, 0.17, 0.2), k.gold, 0.006, rot=(0, 0, -0.6))
    h2 = cube((0.035, 0.62, 0.012), (-0.22, 0.17, 0.21), k.gold, 0.006, rot=(0, 0, 1.0))
    cyl(0.05, 0.03, (0, 0, 0.215), 32, k.gold)
    cyl(0.84, 0.03, (0, 0, 0.25), 96, k.glass)
    c = cyl(0.08, 0.14, (1.04, 0, 0.04), 32, k.gold, (0, math.pi / 2, 0))
    bev(c, 0.01, 2)
    # bracelet: two arcs of links curving away from the camera
    for s in (-1, 1):
        for j in range(7):
            t = j * 0.33
            y = s * (0.95 + 0.32 * j * math.cos(t * 0.6))
            z = -0.15 - 0.22 * j * j * 0.18
            l = cube((0.78, 0.26, 0.14), (0, y, z), k.gold if j % 2 else k.gold_satin, 0.04, rot=(s * (0.2 + j * 0.18), 0, 0))
            cube((0.3, 0.27, 0.15), (0, y, z), k.gold, 0.04, rot=(s * (0.2 + j * 0.18), 0, 0))


@gift(view=(-20, 14))
def handbag():
    k = M()
    pink = micro_bump(pbr('bag', (0.62, 0.08, 0.18), rough=0.4, coat=0.5, sheen=0.3), 260, 0.1, 'voronoi')
    body = cube((1.7, 0.7, 1.15), (0, 0, 0.6), pink, 0.16)
    subsurf(body, 1)
    flap = cube((1.72, 0.1, 0.62), (0, -0.37, 0.92), pink, 0.06)
    cube((0.34, 0.06, 0.24), (0, -0.44, 0.72), k.gold, 0.03)
    torus(0.07, 0.02, (0, -0.48, 0.7), k.gold, rot=(math.pi / 2, 0, 0))
    curve_tube([Vector((-0.55, 0, 1.15)), Vector((-0.45, 0, 1.6)), Vector((0, 0, 1.78)), Vector((0.45, 0, 1.6)), Vector((0.55, 0, 1.15))], 0.05, pink)
    for x in (-0.55, 0.55):
        torus(0.07, 0.022, (x, 0, 1.17), k.gold, rot=(0, math.pi / 2, 0))
    # quilted stitching lines
    stitch = pbr('st', (0.9, 0.85, 0.8), rough=0.6)
    for i in range(-3, 4):
        cube((0.008, 0.004, 1.0), (i * 0.22, -0.355, 0.6), stitch, rot=(0, 0.7, 0))
        cube((0.008, 0.004, 1.0), (i * 0.22, -0.355, 0.6), stitch, rot=(0, -0.7, 0))


@gift(view=(-22, 18))
def briefcase():
    k = M()
    cube((2.0, 0.6, 1.4), (0, 0, 0.7), k.black_leather, 0.1)
    cube((2.04, 0.64, 0.06), (0, 0, 1.06), k.gold, 0.02)
    for x in (-0.8, 0.8):
        cube((0.22, 0.1, 0.26), (x, -0.33, 1.1), k.gold, 0.03)
        cyl(0.05, 0.02, (x, -0.39, 1.1), 24, k.black_lacquer, (math.pi / 2, 0, 0))
    curve_tube([Vector((-0.38, 0, 1.4)), Vector((-0.3, 0, 1.72)), Vector((0.3, 0, 1.72)), Vector((0.38, 0, 1.4))], 0.07, k.black_leather)
    for x in (-0.38, 0.38):
        cube((0.18, 0.18, 0.1), (x, 0, 1.43), k.gold, 0.03)
    for (x, z) in ((-1.0, 0.0), (1.0, 0.0), (-1.0, 1.4), (1.0, 1.4)):
        sphere(0.07, (x * 0.98, -0.28, z + (0.04 if z == 0 else -0.04)), 16, 8, k.gold)
    # money peeking out
    note = micro_bump(pbr('note', (0.32, 0.55, 0.32), rough=0.6), 80, 0.2)
    for i in range(4):
        cube((0.9, 0.42, 0.01), (0.2 - i * 0.12, -0.05, 1.42 + i * 0.012), note, rot=(0.1, 0, 0.2 - i * 0.15))


@gift(view=(-16, 10))
def champagne():
    k = M()
    bottle_g = pbr('bottle', (0.03, 0.12, 0.06), rough=0.05, trans=0.6, ior=1.5, coat=1.0)
    revolve([(0, 0), (0.42, 0), (0.45, 0.05), (0.45, 1.5), (0.4, 1.8), (0.2, 2.2), (0.16, 2.6), (0.18, 2.75), (0.0, 2.75)], bottle_g, 96)
    revolve([(0.43, 1.0), (0.465, 1.0), (0.465, 1.5), (0.43, 1.5)], pbr('label', (0.04, 0.03, 0.03), rough=0.4), 96)
    revolve([(0.418, 1.68), (0.43, 1.7), (0.2, 2.18), (0.165, 2.62), (0.19, 2.76), (0.0, 2.8)], k.gold, 96)
    t = text('ADDA', 0.18, 0.005, 0.002, k.gold, (0, -0.47, 1.3), (math.pi / 2, 0, 0))
    # two crystal flutes
    for s, x in ((-1, -0.95), (1, 0.95)):
        g = revolve([(0, 0), (0.28, 0), (0.28, 0.03), (0.03, 0.06), (0.03, 0.8), (0.18, 1.0), (0.2, 1.7), (0.18, 1.7), (0.17, 1.0), (0.0, 0.88)], k.glass, 64)
        g.location = (x, 0.1 * s, 0)
        bub = pbr('bubbly', (1.0, 0.82, 0.45), rough=0.02, trans=0.85, ior=1.34)
        w = revolve([(0, 0.9), (0.16, 1.0), (0.18, 1.45), (0.0, 1.45)], bub, 48)
        w.location = (x, 0.1 * s, 0)


@gift(view=(-14, 12))
def perfume():
    k = M()
    glass = pbr('pglass', (0.95, 0.75, 0.85), rough=0.0, trans=1.0, ior=1.5, disp=0.02)
    juice = pbr('juice', (0.95, 0.35, 0.55), rough=0.02, trans=0.9, ior=1.33)
    b = cube((1.3, 0.6, 1.3), (0, 0, 0.65), glass, 0.12)
    j = cube((1.12, 0.44, 0.95), (0, 0, 0.57), juice, 0.1)
    revolve([(0, 1.28), (0.18, 1.28), (0.18, 1.45), (0, 1.45)], k.gold, 48)
    cap = gem(k.diamond, 0.42, (0, 0, 1.75), (math.pi, 0, 0.3), 20)
    cap.scale = (0.42, 0.42, 0.55)


@gift(view=(-10, 8))
def lipstick():
    k = M()
    revolve([(0, 0), (0.3, 0), (0.32, 0.03), (0.32, 1.2), (0.29, 1.22), (0, 1.22)], k.gold, 96)
    revolve([(0, 1.22), (0.26, 1.22), (0.26, 1.6), (0, 1.6)], k.gold_satin, 96)
    red = pbr('lip', (0.62, 0.0, 0.06), rough=0.22, sss=0.2, coat=0.4)
    o = revolve([(0, 1.6), (0.22, 1.6), (0.22, 2.05), (0.0, 2.4)], red, 96)
    for v in o.data.vertices:
        if v.co.z > 1.95:
            v.co.z -= (v.co.x + 0.22) * 0.55
    # cap lying behind
    cap = revolve([(0, 0), (0.33, 0), (0.33, 1.1), (0.3, 1.13), (0, 1.13)], k.black_lacquer, 96)
    cap.location = (0.9, 0.45, 0.33)
    cap.rotation_euler = (0, math.pi / 2, 0.5)
    torus(0.32, 0.02, (0.9, 0.45, 0.33), k.gold, rot=(0, math.pi / 2, 0.5))


@gift(view=(-14, 26))
def chocolate():
    k = M()
    box = pbr('box', (0.55, 0.02, 0.08), rough=0.35, coat=0.6, sheen=0.4)
    heart(1.3, 0.4, box, (0, 0, 0.2), (math.pi / 2, 0, 0))
    ins = heart(1.15, 0.1, pbr('ins', (0.85, 0.72, 0.45), rough=0.25, metal=0.8), (0, 0, 0.36), (math.pi / 2, 0, 0))
    choc = pbr('choc', (0.11, 0.045, 0.02), rough=0.32, sss=0.1, coat=0.2)
    milk = pbr('milk', (0.3, 0.16, 0.07), rough=0.32, coat=0.2)
    rnd = random.Random(2)
    spots = [(-0.5, 0.5), (0, 0.45), (0.5, 0.5), (-0.35, 0.02), (0.35, 0.02), (0, -0.45), (-0.75, 0.15), (0.75, 0.15)]
    for i, (x, y) in enumerate(spots):
        if i % 3 == 0:
            h = heart(0.18, 0.12, choc, (x, y, 0.47), (math.pi / 2, 0, 0))
        else:
            s = sphere(0.17, (x, y, 0.47), 32, 16, choc if i % 2 else milk)
            s.scale = (1, 1, 0.75)
        # gold leaf flake on top
        f = cube((0.08, 0.06, 0.005), (x + 0.03, y, 0.6), k.gold, rot=(0, 0, rnd.random()))
    # roses on the rim
    for x, y in ((-0.9, 0.7), (0.9, 0.7)):
        rose_head(k, (x, y, 0.55), 0.35)


def rose_head(k, loc, s, color=(0.62, 0.0, 0.04)):
    petal = pbr('petal', color, rough=0.38, sss=0.5, sss_radius=(1, 0.2, 0.1), sheen=0.5)
    loc = Vector(loc)
    for i in range(18):
        t = i / 17
        a = i * 2.4
        r = (0.06 + 0.38 * t) * s
        p = sphere((0.3 + 0.2 * t) * s, loc + Vector((r * math.cos(a), r * math.sin(a), (0.25 - 0.28 * t) * s)), 24, 12, petal)
        p.scale = (1.0, 0.16 + 0.1 * t, 0.9)
        p.rotation_euler = (math.radians(20 + 50 * t), 0, a + math.pi / 2)
    core = sphere(0.18 * s, loc + Vector((0, 0, 0.27 * s)), 24, 12, petal)
    core.scale = (1, 1, 1.3)


@gift(view=(-14, 20))
def rose():
    k = M()
    rose_head(k, (0, 0, 1.3), 1.3)
    green = pbr('stem', (0.06, 0.25, 0.04), rough=0.45, sss=0.2)
    for kk in range(5):
        a = kk * 2 * math.pi / 5
        leaf((0.3 * math.cos(a), 0.3 * math.sin(a), 0.9), (math.radians(60), 0, a + math.pi / 2), 0.3, green)
    stem([(0, 0, 0.95), (0.05, 0, 0.0), (-0.05, 0, -1.3)], 0.06, green)
    leaf((0.38, 0, -0.1), (0, math.radians(-50), 0.3), 0.45, green)
    leaf((-0.34, 0, -0.55), (0, math.radians(50), -0.4), 0.4, green)
    # dew drops
    for p in ((0.35, -0.5, 1.5), (-0.4, -0.45, 1.25)):
        sphere(0.045, p, 16, 8, k.glass)


@gift(view=(-16, 12))
def cake():
    k = M()
    cream = pbr('cream', (0.95, 0.9, 0.86), rough=0.5, sss=0.4, sss_radius=(1, 0.9, 0.8))
    pinkc = pbr('pinkc', (0.95, 0.55, 0.65), rough=0.45, sss=0.3)
    revolve([(0, 0), (1.15, 0), (1.15, 0.7), (0, 0.7)], pinkc, 96)
    revolve([(0, 0.7), (0.85, 0.7), (0.85, 1.3), (0, 1.3)], cream, 96)
    revolve([(0, 1.3), (0.55, 1.3), (0.55, 1.75), (0, 1.75)], pinkc, 96)
    # piping
    for R, z, n in ((1.15, 0.7, 30), (0.85, 1.3, 24), (0.55, 1.75, 16), (1.15, 0.02, 32)):
        for i in range(n):
            a = 2 * math.pi * i / n
            s = sphere(0.08, (R * math.cos(a), R * math.sin(a), z), 16, 8, cream)
    revolve([(1.14, 0.3), (1.17, 0.3), (1.17, 0.38), (1.14, 0.38)], k.gold, 96)
    # candles
    wax = pbr('wax', (0.9, 0.85, 0.75), rough=0.4, sss=0.4)
    flame = pbr('flame', (1, 0.6, 0.2), emit=(1.0, 0.55, 0.15), emit_str=25)
    for i in range(3):
        a = 2 * math.pi * i / 3
        x, y = 0.28 * math.cos(a), 0.28 * math.sin(a)
        cyl(0.04, 0.4, (x, y, 1.95), 24, wax)
        f = sphere(0.05, (x, y, 2.22), 16, 8, flame)
        f.scale = (1, 1, 2)
    for i in range(6):
        a = 2 * math.pi * i / 6
        sphere(0.07, (0.95 * math.cos(a), 0.95 * math.sin(a), 0.9 + 0.0), 16, 8, pbr('berry', (0.6, 0.0, 0.08), rough=0.2, coat=1, sss=0.3))


# ================================================================== VEHICLES
def wheel(k, loc, r=0.38, w=0.26, rot_z=0.0):
    tire = micro_bump(pbr('tire', (0.02, 0.02, 0.02), rough=0.7), 40, 0.1)
    t = torus(r - 0.07, 0.09, loc, tire, rot=(math.pi / 2, 0, rot_z), maj=64, mino=24)
    t.scale = (1, 1, w / 0.18)
    rim = cyl(r - 0.12, w * 0.85, loc, 48, k.chrome, (math.pi / 2, 0, rot_z))
    for i in range(10):
        a = 2 * math.pi * i / 10
        sp = cube((0.03, 0.03, r - 0.14), m=k.chrome)
        sp.location = Vector(loc) + Matrix.Rotation(rot_z, 3, 'Z') @ Vector((0.0, -w * 0.45, 0))
        sp.rotation_euler = Euler((0, a, rot_z))
        sp.location += Matrix.Rotation(rot_z, 3, 'Z') @ Vector(((r - 0.14) / 2 * math.sin(a), 0, (r - 0.14) / 2 * math.cos(a)))
    cyl(0.07, w * 0.9, loc, 24, k.gold, (math.pi / 2, 0, rot_z))


def supercar(k, paint):
    # low wedge body built from a lofted profile, then smoothed
    me = bpy.data.meshes.new('car')
    bm = bmesh.new()
    # sections along X: (x, half width, z bottom, z top, roof height, roof half width)
    secs = [(-2.1, 0.75, 0.22, 0.55, 0.0, 0.0), (-1.8, 0.95, 0.18, 0.72, 0.0, 0.0), (-1.0, 1.0, 0.16, 0.78, 1.05, 0.62),
            (-0.2, 1.02, 0.16, 0.8, 1.18, 0.7), (0.5, 1.0, 0.16, 0.74, 0.98, 0.55), (1.3, 0.98, 0.18, 0.62, 0.0, 0.0),
            (2.1, 0.85, 0.22, 0.42, 0.0, 0.0), (2.35, 0.7, 0.26, 0.34, 0.0, 0.0)]
    rings = []
    for x, hw, zb, zt, rh, rw in secs:
        top = max(zt, rh)
        prof = [(-hw, zb), (-hw, zt * 0.85), (-hw * 0.92, zt), (-(rw if rh else hw * 0.6), top), ((rw if rh else hw * 0.6), top),
                (hw * 0.92, zt), (hw, zt * 0.85), (hw, zb)]
        rings.append([bm.verts.new((x, y, z)) for y, z in prof])
    for a, b in zip(rings, rings[1:]):
        n = len(a)
        for j in range(n):
            bm.faces.new((a[j], b[j], b[(j + 1) % n], a[(j + 1) % n]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    body = link(bpy.data.objects.new('body', me))
    subsurf(body, 3)
    smooth(body)
    give(body, paint)
    # glass canopy
    can = sphere(1.0, (-0.25, 0, 0.92), 48, 24, pbr('tint', (0.02, 0.02, 0.03), rough=0.02, coat=1.0, spec=1.0))
    can.scale = (1.15, 0.6, 0.3)
    # lights, intakes, wing
    for s in (-1, 1):
        l = sphere(0.14, (2.12, s * 0.62, 0.42), 24, 12, pbr('hl', (1, 1, 1), emit=(0.9, 0.95, 1.0), emit_str=6))
        l.scale = (0.5, 1.6, 0.4)
        r = sphere(0.12, (-2.08, s * 0.6, 0.5), 24, 12, pbr('tl', (1, 0.05, 0.05), emit=(1, 0.05, 0.03), emit_str=10))
        r.scale = (0.4, 1.8, 0.4)
        cube((1.0, 0.04, 0.16), (0.2, s * 1.02, 0.42), k.black_lacquer, 0.02)
    cube((0.4, 1.9, 0.05), (-2.05, 0, 0.98), k.black_lacquer, 0.02)
    for s in (-1, 1):
        cube((0.12, 0.05, 0.38), (-2.0, s * 0.7, 0.8), k.black_lacquer, 0.02)
    for x in (1.35, -1.35):
        for s in (-1, 1):
            wheel(k, (x, s * 0.92, 0.38))


MODELS = os.path.join(os.path.dirname(__file__), 'models')
KHRONOS = 'https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/'


def load_glb(name):
    """CC0 / CC-BY sample models from the Khronos glTF sample set (credited in the app)."""
    p = os.path.join(MODELS, name + '.glb')
    if not os.path.exists(p):
        import urllib.request
        os.makedirs(MODELS, exist_ok=True)
        urllib.request.urlretrieve(KHRONOS + name + '/glTF-Binary/' + name + '.glb', p)
    bpy.ops.import_scene.gltf(filepath=p)


def concept_car(paint):
    load_glb('CarConcept')
    k = M()
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH':
            continue
        for slot in o.material_slots:
            m = slot.material
            if not m:
                continue
            if m.name.startswith('Paint'):
                slot.material = paint
            elif m.name.startswith('License'):
                slot.material = k.black_lacquer
            elif m.name.startswith('Rim'):
                slot.material = k.gold


@gift(view=(-35, 12))
def car():
    k = M()
    concept_car(k.paint((0.55, 0.0, 0.02), 'red_paint'))


@gift(view=(-35, 12))
def vip_car():
    concept_car(pbr('gold_paint', (0.95, 0.66, 0.22), rough=0.18, metal=1.0, coat=1.0, coat_rough=0.02))


@gift(view=(-30, 14))
def helicopter():
    k = M()
    paint = k.paint((0.02, 0.02, 0.03), 'heli', True)
    b = sphere(1.0, (0, 0, 1.0), 64, 32, paint)
    b.scale = (1.5, 0.75, 0.7)
    tail = cone(0.35, 0.1, 2.6, (-2.4, 0, 1.15), m=paint, rot=(0, math.pi / 2, 0))
    win = sphere(1.0, (0.75, 0, 1.15), 48, 24, pbr('hw', (0.05, 0.08, 0.1), rough=0.02, coat=1, spec=1))
    win.scale = (0.75, 0.68, 0.5)
    cube((0.9, 0.06, 0.06), (-0.1, 0, 1.0), k.gold, 0.02).scale = (3.4, 13, 1)
    for s in (-1, 1):
        curve_tube([Vector((-1.0, s * 0.55, 0.1)), Vector((0.9, s * 0.55, 0.1)), Vector((1.3, s * 0.55, 0.3))], 0.05, k.chrome)
        for x in (-0.5, 0.4):
            curve_tube([Vector((x, s * 0.55, 0.1)), Vector((x, s * 0.45, 0.55))], 0.04, k.chrome)
    cyl(0.12, 0.3, (0, 0, 1.75), 32, k.chrome)
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        bl = cube((2.6, 0.18, 0.03), (1.3 * math.cos(a), 1.3 * math.sin(a), 1.92), k.black_lacquer, 0.01, rot=(0.05, 0, a))
    cyl(0.2, 0.06, (-3.6, 0.12, 1.3), 32, k.chrome, (math.pi / 2, 0, 0))
    for i in range(3):
        a = 2 * math.pi * i / 3
        cube((0.05, 0.02, 0.5), (-3.6 + 0.2 * math.cos(a), 0.16, 1.3 + 0.2 * math.sin(a)), k.black_lacquer, rot=(0, a, 0))
    cube((0.5, 0.05, 0.5), (-3.55, 0, 1.4), paint, 0.05, rot=(0, -0.4, 0))
    # gold pinstripe
    st = torus(1.0, 0.012, (0, 0, 0.95), k.gold, rot=(0, 0, 0))
    st.scale = (1.5, 0.76, 1)


def hull(k, length, beam, depth, paint):
    me = bpy.data.meshes.new('hull')
    bm = bmesh.new()
    n = 24
    rings = []
    for i in range(n + 1):
        t = i / n
        x = -length / 2 + length * t
        bw = beam * (1 - (max(0, t - 0.55) / 0.45) ** 1.8) if t > 0.55 else beam * (0.85 + 0.15 * t / 0.55)
        bw = max(bw, 0.02)
        dz = depth * (1 - (max(0, t - 0.7) / 0.3) ** 2 * 0.6)
        prof = [(-bw, depth * 0.55), (-bw * 0.9, 0), (-bw * 0.4, -dz * 0.5), (0, -dz * 0.6), (bw * 0.4, -dz * 0.5), (bw * 0.9, 0), (bw, depth * 0.55)]
        rings.append([bm.verts.new((x, y, z)) for y, z in prof])
    for a, b in zip(rings, rings[1:]):
        for j in range(len(a) - 1):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = link(bpy.data.objects.new('hull', me))
    subsurf(o, 2)
    smooth(o)
    give(o, paint)
    return o


@gift(view=(-32, 14))
def yacht():
    k = M()
    hull(k, 5.0, 0.85, 0.7, k.white_lacquer)
    deck = pbr('teak', (0.35, 0.18, 0.07), rough=0.45)
    micro_bump(deck, 30, 0.2, 'wave')
    cube((4.2, 1.5, 0.05), (-0.2, 0, 0.4), deck, 0.02)
    cube((2.6, 1.3, 0.5), (-0.5, 0, 0.68), k.white_lacquer, 0.12)
    cube((2.62, 1.32, 0.16), (-0.5, 0, 0.62), pbr('ywin', (0.02, 0.04, 0.06), rough=0.02, coat=1, spec=1), 0.06)
    cube((1.6, 1.0, 0.4), (-0.75, 0, 1.12), k.white_lacquer, 0.1)
    cube((1.62, 1.02, 0.13), (-0.75, 0, 1.12), pbr('ywin2', (0.02, 0.04, 0.06), rough=0.02, coat=1, spec=1), 0.05)
    cube((0.8, 0.7, 0.3), (-0.9, 0, 1.45), k.white_lacquer, 0.08)
    cyl(0.03, 0.8, (-0.9, 0, 1.95), 16, k.chrome)
    cube((0.4, 0.02, 0.02), (-0.9, 0, 2.1), k.chrome)
    stripe = torus(1.0, 0.025, (0, 0, 0.18), k.gold)
    stripe.scale = (2.4, 0.86, 1)
    # rails
    for s in (-1, 1):
        curve_tube([Vector((1.9, s * 0.0, 0.62)), Vector((1.0, s * 0.68, 0.62)), Vector((-2.3, s * 0.78, 0.62))], 0.015, k.chrome)
    # water splash ring
    water = pbr('water', (0.6, 0.85, 1.0), rough=0.05, trans=0.9, ior=1.33)
    w = torus(2.8, 0.06, (0.2, 0, -0.3), water)
    w.scale = (1, 0.5, 1)


@gift(view=(-30, 16))
def cruise():
    k = M()
    hull(k, 6.4, 1.1, 0.95, pbr('navy', (0.02, 0.04, 0.12), rough=0.3, coat=1.0))
    cube((5.6, 2.0, 0.08), (-0.3, 0, 0.55), k.white_lacquer, 0.02)
    for i, (L, z) in enumerate(((5.0, 0.85), (4.2, 1.2), (3.2, 1.55), (2.0, 1.88))):
        cube((L, 1.9 - i * 0.2, 0.32), (-0.5 - i * 0.1, 0, z), k.white_lacquer, 0.06)
        cube((L + 0.02, 1.92 - i * 0.2, 0.08), (-0.5 - i * 0.1, 0, z + 0.04), pbr('cwin', (0.03, 0.05, 0.08), rough=0.02, coat=1, spec=1), 0.02)
    for x in (-1.0, 0.0):
        c = cyl(0.25, 0.7, (x, 0, 2.3), 32, pbr('funnel', (0.7, 0.05, 0.05), rough=0.3, coat=1))
        cyl(0.26, 0.12, (x, 0, 2.6), 32, k.gold)
    stripe = torus(1.0, 0.03, (0, 0, 0.35), k.gold)
    stripe.scale = (3.1, 1.12, 1)
    water = pbr('water', (0.6, 0.85, 1.0), rough=0.05, trans=0.9, ior=1.33)
    w = torus(3.6, 0.08, (0, 0, -0.42), water)
    w.scale = (1, 0.45, 1)


@gift(view=(-35, 18))
def jet():
    k = M()
    paint = k.white_lacquer
    f = sphere(1.0, (0, 0, 0), 64, 32, paint)
    f.scale = (3.0, 0.42, 0.42)
    nose = sphere(0.42, (2.6, 0, -0.02), 48, 24, paint)
    nose.scale = (1.4, 1, 0.95)
    win = pbr('jwin', (0.02, 0.04, 0.08), rough=0.02, coat=1, spec=1)
    for i in range(10):
        w = sphere(0.06, (1.6 - i * 0.32, -0.38, 0.1), 16, 8, win)
        w.scale = (1, 0.4, 0.8)
    cock = sphere(0.3, (2.95, 0, 0.12), 32, 16, win)
    cock.scale = (0.9, 1.05, 0.4)
    for s in (-1, 1):
        wg = cube((1.3, 2.6, 0.08), (0.0, s * 1.5, -0.12), paint, 0.03, rot=(s * -0.06, 0, s * 0.42))
        tip = cube((0.3, 0.05, 0.5), (-0.55, s * 2.75, 0.1), k.gold, 0.02, rot=(0, -0.2, 0))
        e = cyl(0.2, 0.9, (-1.7, s * 0.6, 0.35), 32, k.chrome, (0, math.pi / 2, 0))
        cyl(0.17, 0.92, (-1.7, s * 0.6, 0.35), 32, k.black_lacquer, (0, math.pi / 2, 0))
        cube((0.8, 0.9, 0.06), (-2.8, s * 0.5, 0.45), paint, 0.02, rot=(0, 0, s * 0.3))
    cube((0.9, 0.06, 1.0), (-2.75, 0, 0.75), paint, 0.03, rot=(0, -0.45, 0))
    stripe = torus(1.0, 0.02, (0, 0, 0.0), k.gold)
    stripe.scale = (3.0, 0.43, 1)


@gift(view=(-24, 14))
def galaxy_rocket():
    k = M()
    body = revolve([(0, -1.4), (0.5, -1.4), (0.62, -0.8), (0.65, 0.4), (0.55, 1.2), (0.3, 1.9), (0.0, 2.3)], k.white_lacquer, 96)
    revolve([(0.63, -0.2), (0.665, -0.2), (0.665, 0.0), (0.63, 0.0)], k.gold, 96)
    revolve([(0.47, 1.4), (0.5, 1.4), (0.38, 1.7), (0.35, 1.7)], k.gold, 96)
    w = cyl(0.25, 0.1, (0, -0.65, 0.6), 48, k.gold, (math.pi / 2, 0, 0))
    cyl(0.19, 0.12, (0, -0.66, 0.6), 48, pbr('port', (0.2, 0.5, 1.0), rough=0.02, coat=1, emit=(0.2, 0.5, 1.0), emit_str=1.5), (math.pi / 2, 0, 0))
    red = pbr('rred', (0.7, 0.02, 0.05), rough=0.25, coat=1)
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        fin = extrude_shape([(0, 0), (0.8, -0.4), (0.8, -0.9), (0, -0.4)], 0.08, red, 0.03, 'fin')
        fin.location = (0.55 * math.cos(a), 0.55 * math.sin(a), -0.6)
        fin.rotation_euler = (0, 0, a - math.pi / 2)
        fin.rotation_mode = 'XYZ'
    revolve([(0, 2.3), (0.06, 2.3), (0.0, 2.5)], k.gold, 32)
    cone(0.4, 0.55, 0.3, (0, 0, -1.55), m=k.chrome)
    flame = pbr('rflame', (1, 0.5, 0.1), emit=(1.0, 0.55, 0.12), emit_str=18, trans=0.0)
    fl = cone(0.42, 0.0, 1.6, (0, 0, -2.5), m=flame, rot=(math.pi, 0, 0))
    core = cone(0.22, 0.0, 1.0, (0, 0, -2.2), m=pbr('core', (1, 1, 1), emit=(1, 0.95, 0.8), emit_str=30), rot=(math.pi, 0, 0))
    for i in range(14):
        a = 2 * math.pi * i / 14
        s = ico(0.06, (2.0 * math.cos(a), 1.0 * math.sin(a), 0.5 + 1.5 * math.sin(a * 3)), 2, pbr('star%d' % i, (1, 1, 1), emit=(1, 0.9, 0.6), emit_str=12))


# ================================================================== ARCHITECTURE & BIG
def tower(k, x, y, r, h, wall, roof, z=0):
    revolve([(0, z), (r, z), (r, z + h), (r * 1.15, z + h), (r * 1.15, z + h + 0.12), (0, z + h + 0.12)], wall, 48).location = (x, y, 0)
    cone(r * 1.25, 0.0, h * 0.7, (x, y, z + h + 0.12 + h * 0.35), m=roof)
    sphere(r * 0.14, (x, y, z + h + 0.15 + h * 0.7), 16, 8, k.gold)
    for i in range(8):
        a = 2 * math.pi * i / 8
        w = cube((0.06, 0.03, 0.14), (x + r * 1.0 * math.cos(a), y + r * 1.0 * math.sin(a), z + h * 0.7), pbr('cw', (1, 0.8, 0.4), emit=(1, 0.7, 0.3), emit_str=4), rot=(0, 0, a + math.pi / 2))


@gift(view=(-20, 14))
def castle():
    k = M()
    wall = micro_bump(pbr('stone', (0.92, 0.88, 0.95), rough=0.45, coat=0.2), 30, 0.08)
    roof = pbr('roof', (0.25, 0.3, 0.9), rough=0.25, coat=1.0, metal=0.3)
    cube((2.4, 1.4, 1.0), (0, 0, 0.5), wall, 0.03)
    for i in range(9):
        cube((0.16, 1.42, 0.16), (-1.12 + i * 0.28, 0, 1.08), wall, 0.01)
    tower(k, -1.25, -0.7, 0.32, 1.5, wall, roof)
    tower(k, 1.25, -0.7, 0.32, 1.5, wall, roof)
    tower(k, -1.25, 0.7, 0.3, 1.3, wall, roof)
    tower(k, 1.25, 0.7, 0.3, 1.3, wall, roof)
    tower(k, 0, 0.1, 0.45, 2.3, wall, roof)
    tower(k, -0.55, 0.2, 0.22, 2.0, wall, roof)
    tower(k, 0.55, 0.2, 0.22, 2.0, wall, roof)
    door = extrude_shape([(-0.25, 0), (0.25, 0), (0.25, 0.45), (0, 0.65), (-0.25, 0.45)], 0.06, k.gold, 0.02, 'door')
    door.location = (0, -0.72, 0.0)
    cloud = pbr('cloud', (1, 1, 1), rough=0.9, sss=0.6, sss_radius=(1, 1, 1))
    rnd = random.Random(5)
    for i in range(16):
        a = rnd.uniform(0, 2 * math.pi)
        sphere(rnd.uniform(0.3, 0.55), (1.7 * math.cos(a), 1.2 * math.sin(a), rnd.uniform(-0.15, 0.1)), 32, 16, cloud)


@gift(view=(-18, 14))
def cp_castle():
    k = M()
    wall = pbr('pstone', (1.0, 0.72, 0.8), rough=0.4, coat=0.4)
    roof = pbr('proof', (0.75, 0.05, 0.25), rough=0.2, coat=1.0)
    cube((2.2, 1.2, 0.9), (0, 0, 0.45), wall, 0.04)
    for x in (-1.15, 1.15):
        tower(k, x, -0.55, 0.3, 1.4, wall, roof)
    tower(k, 0, 0.1, 0.42, 2.0, wall, roof)
    big = heart(0.8, 0.25, pbr('hgem', (1.0, 0.1, 0.3), rough=0.0, trans=1.0, ior=1.8, disp=0.03), (0, -0.6, 1.25), (0, 0, 0))
    big.location = (0, -0.75, 1.3)
    for i in range(14):
        a = 2 * math.pi * i / 14
        heart(0.14, 0.06, pbr('hh%d' % i, (1, 0.25, 0.45), rough=0.2, coat=1), (2.0 * math.cos(a), 1.2 * math.sin(a), 0.2 + 0.25 * math.sin(a * 2)), (0, 0, a))
    cloud = pbr('pcloud', (1, 0.85, 0.92), rough=0.9, sss=0.6, sss_radius=(1, 1, 1))
    rnd = random.Random(6)
    for i in range(14):
        a = rnd.uniform(0, 2 * math.pi)
        sphere(rnd.uniform(0.3, 0.5), (1.6 * math.cos(a), 1.1 * math.sin(a), rnd.uniform(-0.15, 0.05)), 32, 16, cloud)


@gift(view=(-18, 12))
def palace():
    k = M()
    marble = micro_bump(pbr('marble', (0.95, 0.94, 0.92), rough=0.18, coat=0.6, sss=0.1), 6, 0.05)
    cube((4.2, 2.2, 0.25), (0, 0, 0.12), marble, 0.03)
    cube((3.6, 1.6, 1.0), (0, 0.1, 0.75), marble, 0.03)
    for i in range(9):
        x = -1.6 + i * 0.4
        revolve([(0, 0), (0.11, 0), (0.1, 0.05), (0.085, 0.1), (0.075, 0.95), (0.1, 1.0), (0, 1.0)], marble, 32).location = (x, -0.78, 0.25)
    cube((3.7, 0.3, 0.12), (0, -0.78, 1.31), k.gold, 0.02)
    dome = sphere(0.9, (0, 0.1, 1.3), 64, 32, k.gold)
    dome.scale = (1, 1, 1.15)
    revolve([(0, 2.25), (0.08, 2.25), (0.02, 2.65), (0, 2.65)], k.gold, 32).location = (0, 0.1, 0)
    for x in (-1.9, 1.9):
        revolve([(0, 0.25), (0.18, 0.25), (0.15, 2.3), (0.22, 2.35), (0.0, 2.75)], marble, 48).location = (x, 0.1, 0)
        sphere(0.2, (x, 0.1, 2.55), 32, 16, k.gold)
    for x in (-1.1, 1.1):
        d = sphere(0.42, (x, 0.2, 1.3), 48, 24, k.gold)
        d.scale = (1, 1, 1.1)
    water = pbr('pool', (0.3, 0.6, 0.9), rough=0.02, trans=0.6, ior=1.33, coat=1)
    cube((2.4, 0.5, 0.04), (0, -1.6, 0.04), water)


@gift(view=(-18, 14))
def vip_palace():
    k = M()
    G['palace']()
    for o in bpy.context.scene.objects:
        if o.type == 'MESH' and o.data.materials and o.data.materials[0].name.startswith('marble'):
            o.data.materials[0] = pbr('blackmarble', (0.02, 0.02, 0.025), rough=0.12, coat=1.0)
    text('VIP', 0.4, 0.04, 0.01, k.gold, (0, -0.95, 1.5), (math.pi / 2, 0, 0))


@gift(view=(-22, 16))
def ferris():
    k = M()
    R = 1.6
    for y in (-0.25, 0.25):
        torus(R, 0.035, (0, y, 2.0), k.gold, rot=(math.pi / 2, 0, 0), maj=128)
        torus(R * 0.55, 0.025, (0, y, 2.0), k.gold, rot=(math.pi / 2, 0, 0))
    for i in range(16):
        a = 2 * math.pi * i / 16
        for y in (-0.25, 0.25):
            sp = cube((0.02, 0.02, R), (R / 2 * math.cos(a), y, 2.0 + R / 2 * math.sin(a)), k.gold, rot=(0, -a + math.pi / 2, 0))
        lb = sphere(0.04, (R * math.cos(a), -0.28, 2.0 + R * math.sin(a)), 12, 6, pbr('bulb%d' % i, (1, 0.8, 0.5), emit=(1, 0.75, 0.4), emit_str=15))
    cols = [(0.9, 0.2, 0.4), (0.2, 0.5, 0.95), (0.95, 0.75, 0.2), (0.3, 0.8, 0.5)]
    for i in range(8):
        a = 2 * math.pi * i / 8
        cab = sphere(0.2, (R * math.cos(a), 0, 2.0 + R * math.sin(a) - 0.25), 32, 16, pbr('cab%d' % i, cols[i % 4], rough=0.2, coat=1))
        cab.scale = (1, 1.3, 1)
    cyl(0.12, 0.7, (0, 0, 2.0), 32, k.chrome, (math.pi / 2, 0, 0))
    for s in (-1, 1):
        for y in (-0.38, 0.38):
            curve_tube([Vector((0, y, 2.0)), Vector((s * 1.1, y, 0.0))], 0.05, k.white_lacquer)
    cube((3.0, 1.2, 0.12), (0, 0, 0.0), k.white_lacquer, 0.03)


# ================================================================== LOVE / CP / FRIEND
@gift(view=(-16, 14))
def cp_rings():
    k = M()
    for i, (m, x, rot) in enumerate(((k.gold, -0.42, (math.pi / 2, 0.35, 0.2)), (k.rose_gold, 0.42, (math.pi / 2, -0.35, -0.2)))):
        b = torus(0.75, 0.08, (x, 0, 0.9), m, rot=rot, maj=128, mino=32)
        b.scale = (1, 1, 1.4)
    gem(k.diamond, 0.22, (-0.42 + 0.0, -0.05, 1.72), (0.0, 0.35, 0.2), 24)
    for i in range(10):
        a = 2 * math.pi * i / 10
        gem(k.diamond, 0.03, (0.42 + 0.76 * math.cos(a) * 0.95, 0.76 * math.sin(a) * 0.3 - 0.05, 0.9 + 0.76 * math.sin(a)), (0, 0, a))
    box = pbr('rbox', (0.5, 0.02, 0.08), rough=0.85, sheen=1.0, sheen_tint=(1, 0.5, 0.55))
    cube((2.4, 1.3, 0.35), (0, 0.2, 0.0), box, 0.12)
    heart(0.25, 0.1, k.gold, (0, -0.48, 0.05), (0, 0, 0))


@gift(view=(-14, 12))
def cp_lock():
    k = M()
    pink = k.rose_gold
    h = heart(1.1, 0.42, pink, (0, 0, 0.9), (0, 0, 0))
    h.location = (0, 0, 0.0)
    sh = torus(0.42, 0.08, (0, 0, 1.15), k.silver, rot=(math.pi / 2, 0, 0))
    sh.scale = (1, 1.4, 1)
    for o in [sh]:
        pass
    key = extrude_shape([(-0.06, -0.1), (0.06, -0.1), (0.04, 0.12), (0.12, 0.25), (0, 0.35), (-0.12, 0.25), (-0.04, 0.12)], 0.08, k.black_lacquer, 0.01, 'kh')
    key.location = (0, -0.24, 0.0)
    gem(k.diamond, 0.09, (0, -0.24, 0.45), (math.pi / 2, 0, 0))
    for i, (x, z) in enumerate(((-0.55, 0.35), (0.55, 0.35), (-0.4, -0.35), (0.4, -0.35))):
        gem(k.gem((1.0, 0.15, 0.4)), 0.05, (x, -0.24, z), (math.pi / 2, 0, 0))


@gift(view=(-16, 20))
def cp_letter():
    k = M()
    paper = micro_bump(pbr('paper', (0.97, 0.93, 0.86), rough=0.7, sss=0.2), 90, 0.1)
    env = cube((2.2, 1.4, 0.08), (0, 0, 0.04), paper, 0.02)
    flap = extrude_shape([(-1.1, 0.7), (1.1, 0.7), (0, -0.1)], 0.02, paper, 0.01, 'flap')
    flap.rotation_euler = (math.pi / 2, 0, 0)
    flap.location = (0, 0, 0.1)
    for v in flap.data.vertices:
        pass
    wax = pbr('wax', (0.55, 0.0, 0.05), rough=0.3, coat=0.6, sss=0.2)
    s = cyl(0.3, 0.08, (0, 0.05, 0.16), 48, wax)
    bev(s, 0.04, 4)
    heart(0.16, 0.04, wax, (0, 0.05, 0.22), (math.pi / 2, 0, 0))
    rose_head(k, (0.85, 0.35, 0.3), 0.45)
    rose_head(k, (-0.8, -0.4, 0.3), 0.35, (0.85, 0.1, 0.3))


@gift(view=(-24, 18))
def cp_swans():
    k = M()
    white = pbr('swan', (0.96, 0.95, 0.93), rough=0.55, sheen=0.8, sss=0.3, sss_radius=(1, 1, 1))
    beak = pbr('beak', (0.95, 0.45, 0.1), rough=0.3, coat=0.5)
    for s in (-1, 1):
        b = sphere(0.65, (s * 0.65, 0, 0.45), 48, 24, white)
        b.scale = (1.3, 0.75, 0.6)
        tail = cone(0.3, 0.0, 0.6, (s * 1.35, 0, 0.7), m=white, rot=(0, s * -1.1, 0))
        # neck bending toward the partner: together they make a heart
        pts = [Vector((s * 0.95, 0, 0.6)), Vector((s * 0.9, 0, 1.3)), Vector((s * 0.6, 0, 1.85)), Vector((s * 0.25, 0, 1.7)), Vector((s * 0.12, 0, 1.25))]
        curve_tube(pts, 0.11, white, 48)
        h = sphere(0.17, (s * 0.2, 0, 1.78), 32, 16, white)
        h.scale = (1.2, 0.9, 1)
        bk = cone(0.07, 0.0, 0.32, (s * 0.04, 0, 1.7), m=beak, rot=(0, s * -2.2, 0))
        sphere(0.025, (s * 0.24, -0.14, 1.84), 12, 6, k.black_lacquer)
        wing = sphere(0.5, (s * 0.7, 0, 0.7), 32, 16, white)
        wing.scale = (1.2, 0.8, 0.45)
        wing.rotation_euler = (0, s * 0.3, 0)
    water = pbr('swater', (0.4, 0.75, 1.0), rough=0.03, trans=0.85, ior=1.33)
    w = cyl(2.2, 0.08, (0, 0, 0.12), 96, water)
    w.scale = (1, 0.55, 1)
    heart(0.3, 0.1, pbr('hpink', (1, 0.2, 0.4), rough=0.15, coat=1), (0, 0, 2.3), (0, 0, 0))


@gift(view=(-14, 12))
def cp_cake():
    k = M()
    white = pbr('fond', (0.97, 0.95, 0.93), rough=0.35, sss=0.3, sss_radius=(1, 1, 1), sheen=0.3)
    for i, (r, z, h) in enumerate(((1.1, 0, 0.7), (0.8, 0.7, 0.6), (0.52, 1.3, 0.5))):
        revolve([(0, z), (r, z), (r, z + h), (0, z + h)], white, 96)
        revolve([(r - 0.01, z + 0.02), (r + 0.03, z + 0.02), (r + 0.03, z + 0.1), (r - 0.01, z + 0.1)], k.gold, 96)
        for j in range(int(28 * r)):
            a = 2 * math.pi * j / int(28 * r)
            sphere(0.04, (r * math.cos(a), r * math.sin(a), z + h), 12, 6, k.pearl)
    for i in range(5):
        a = -math.pi / 2 + (i - 2) * 0.45
        rose_head(k, (1.1 * math.cos(a), 1.1 * math.sin(a), 0.72), 0.22, (0.95, 0.55, 0.65))
    # topper: two small gold hearts
    for s in (-1, 1):
        heart(0.18, 0.05, k.gold, (s * 0.12, 0, 2.05), (0, 0, s * -0.3))


@gift(view=(-18, 16))
def friend_cheers():
    k = M()
    beer = pbr('beer', (1.0, 0.62, 0.12), rough=0.03, trans=0.6, ior=1.33, sss=0.4, sss_radius=(1, 0.6, 0.2))
    foam = pbr('foam', (0.98, 0.96, 0.92), rough=0.8, sss=0.5, sss_radius=(1, 1, 1))
    for s in (-1, 1):
        g = revolve([(0, 0), (0.42, 0), (0.45, 0.03), (0.5, 1.5), (0.47, 1.5), (0.42, 0.06), (0, 0.06)], k.glass, 64)
        g.location = (s * 0.48, 0, 0)
        g.rotation_euler = (0, s * -0.25, 0)
        b = revolve([(0, 0.06), (0.41, 0.06), (0.46, 1.3), (0, 1.3)], beer, 64)
        b.location = (s * 0.48, 0, 0)
        b.rotation_euler = (0, s * -0.25, 0)
        f = sphere(0.5, (s * 0.48 - s * 0.3, 0, 1.4), 32, 16, foam)
        f.scale = (1, 1, 0.45)
        h = torus(0.3, 0.07, (s * 0.95, 0, 0.75), k.glass, rot=(math.pi / 2, 0, 0))
        h.rotation_euler = (math.pi / 2, s * -0.25, 0)
    for i in range(10):
        a = random.Random(i).uniform(0, 2 * math.pi)
        sphere(0.05, (0.4 * math.cos(a), -0.2, 1.75 + 0.3 * math.sin(a)), 12, 6, foam)


@gift(view=(-16, 30))
def friend_band():
    k = M()
    cols = [(0.9, 0.2, 0.3), (0.2, 0.55, 0.95), (0.95, 0.75, 0.15), (0.3, 0.8, 0.45)]
    for i in range(4):
        t = torus(0.95, 0.06, (0, 0, 0.08 * i), pbr('thr%d' % i, cols[i], rough=0.6, sheen=0.6), maj=96)
    for i in range(16):
        a = 2 * math.pi * i / 16
        sphere(0.1, (0.95 * math.cos(a), 0.95 * math.sin(a), 0.12), 24, 12, k.gold if i % 4 == 0 else k.pearl)
    letters = 'BFF'
    for j, ch in enumerate(letters):
        a = -math.pi / 2 + (j - 1) * 0.28
        cube((0.2, 0.08, 0.22), (0.98 * math.cos(a), 0.98 * math.sin(a), 0.12), k.white_lacquer, 0.03, rot=(0, 0, a + math.pi / 2))
        text(ch, 0.16, 0.01, 0.003, k.gold, (1.03 * math.cos(a), 1.03 * math.sin(a), 0.12), (math.pi / 2, 0, a + math.pi / 2))
    heart(0.2, 0.08, k.rose_gold, (0, -0.98, 0.42), (0, 0, 0))


@gift(view=(-16, 10))
def friend_trophy():
    k = M()
    revolve([(0, 0), (0.75, 0), (0.75, 0.3), (0.55, 0.32), (0.55, 0.62), (0.18, 0.66), (0.12, 1.0), (0.2, 1.1), (0.15, 1.2),
             (0.25, 1.25), (0.7, 1.6), (0.82, 2.4), (0.78, 2.42), (0.66, 1.65), (0.0, 1.35)], k.gold, 128)
    cube((1.0, 0.04, 0.24), (0, -0.56, 0.45), k.black_lacquer, 0.01)
    text('BEST FRIENDS', 0.1, 0.005, 0.002, k.gold, (0, -0.585, 0.45), (math.pi / 2, 0, 0))
    for s in (-1, 1):
        curve_tube([Vector((s * 0.75, 0, 2.2)), Vector((s * 1.2, 0, 2.1)), Vector((s * 1.15, 0, 1.6)), Vector((s * 0.72, 0, 1.55))], 0.06, k.gold)
    star = star_mesh(k.gold, 0.15)
    star.scale = (0.5, 0.5, 0.5)
    star.location = (0, -0.84, 1.95)
    star.rotation_euler = (math.pi / 2, 0, 0)


@gift(view=(-24, 10))
def friend_boombox():
    k = M()
    load_glb('BoomBox')
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.scale = (40, 40, 40)
    bpy.context.view_layer.update()
    for i in range(3):
        n = text('♪', 0.25, 0.03, 0.008, k.gold, (-0.5 + i * 0.5, -0.3, 0.75 + 0.15 * (i % 2)), (math.pi / 2, 0, 0.2 * (i - 1)))


# ================================================================== LUCKY
@gift(view=(-8, 14))
def lucky_coin():
    k = M()
    c = revolve([(0, -0.1), (1.0, -0.1), (1.05, -0.05), (1.05, 0.05), (1.0, 0.1), (0.85, 0.1), (0.82, 0.06), (0, 0.06)], k.gold, 128)
    c.rotation_euler = (math.pi / 2, 0, 0)
    clover = pbr('clover', (0.02, 0.55, 0.12), rough=0.15, coat=1.0)
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        h = heart(0.36, 0.12, clover)
        h.rotation_euler = (0, a + math.pi, 0)
        h.location = (0.3 * math.cos(a), -0.12, 0.3 * math.sin(a))
    sphere(0.09, (0, -0.16, 0), 16, 8, k.gold)
    for i in range(24):
        a = 2 * math.pi * i / 24
        sphere(0.035, (0.92 * math.cos(a), -0.08, 0.92 * math.sin(a)), 12, 6, k.gold)


@gift(view=(-6, 10))
def lucky_clover():
    k = M()
    leafm = pbr('cl', (0.03, 0.55, 0.1), rough=0.2, coat=0.8, sss=0.3, sss_radius=(0.3, 1, 0.3))
    for i in range(4):
        a = math.pi / 4 + math.pi / 2 * i
        h = heart(0.6, 0.08, leafm)
        h.rotation_euler = (0, a + math.pi, 0)
        h.location = (0.5 * math.cos(a), 0, 1.4 + 0.5 * math.sin(a))
    sphere(0.1, (0, -0.06, 1.4), 16, 8, k.gold)
    st = curve_tube([Vector((0, 0, 1.35)), Vector((0.1, 0, 0.8)), Vector((0.35, 0, 0.1))], 0.06, leafm)
    for i in range(10):
        a = 2 * math.pi * i / 10
        gem(k.diamond, 0.05, (1.45 * math.cos(a), -0.2, 1.4 + 1.3 * math.sin(a)), (math.pi / 2, 0, a))


@gift(view=(-24, 20))
def lucky_box():
    k = M()
    red = pbr('lb', (0.7, 0.02, 0.05), rough=0.3, coat=1.0)
    cube((1.4, 1.4, 1.2), (0, 0, 0.6), red, 0.05)
    cube((1.52, 1.52, 0.3), (0, 0, 1.3), red, 0.05)
    for r in (0, math.pi / 2):
        cube((0.25, 1.56, 1.56), (0, 0, 0.75), k.gold, 0.02, rot=(0, 0, r))
    for s in (-1, 1):
        b = torus(0.3, 0.07, (s * 0.28, 0, 1.6), k.gold, rot=(0, s * 0.9, 0))
        b.scale = (1, 0.6, 1)
    text('?', 0.7, 0.06, 0.015, k.gold, (0, -0.72, 0.6), (math.pi / 2, 0, 0))
    for i in range(10):
        a = random.Random(i).uniform(0, 2 * math.pi)
        c = cyl(0.12, 0.025, (1.0 * math.cos(a), 1.0 * math.sin(a), 0.04), 32, k.gold)


@gift(view=(-12, 12))
def lucky_star():
    k = M()
    st = star_mesh(k.gold, 0.45)
    st.rotation_euler = (math.pi / 2, 0, 0.1)
    st.location = (0, 0, 1.2)
    gem(k.diamond, 0.25, (0, -0.4, 1.2), (math.pi / 2, 0, 0))
    for i in range(12):
        a = 2 * math.pi * i / 12
        s = star_mesh(pbr('ss%d' % i, (1, 0.85, 0.4), metal=1, rough=0.2), 0.2)
        s.scale = (0.18, 0.18, 0.18)
        s.location = (1.5 * math.cos(a), 0.0, 1.2 + 1.1 * math.sin(a))
        s.rotation_euler = (math.pi / 2, 0, a)


# ================================================================== simpler classics re-shot
@gift(view=(-16, 14))
def teddy():
    k = M()
    fur = pbr('fur', (0.55, 0.33, 0.17), rough=0.9, sheen=1.0, sheen_tint=(1, 0.85, 0.7), sss=0.2)
    micro_bump(fur, 400, 0.6)
    muz = pbr('muz', (0.85, 0.7, 0.55), rough=0.9, sheen=1.0)
    micro_bump(muz, 400, 0.5)
    b = sphere(0.85, (0, 0, 0.9), 48, 24, fur); b.scale = (1, 0.85, 1.05)
    sphere(0.5, (0, -0.55, 0.8), 32, 16, muz).scale = (1, 0.5, 1.1)
    h = sphere(0.65, (0, 0, 2.05), 48, 24, fur)
    sphere(0.26, (0, -0.55, 1.95), 32, 16, muz).scale = (1.1, 0.8, 0.8)
    sphere(0.08, (0, -0.76, 2.03), 16, 8, k.black_lacquer).scale = (1.3, 1, 0.9)
    for s in (-1, 1):
        sphere(0.07, (s * 0.24, -0.56, 2.22), 16, 8, k.black_lacquer)
        sphere(0.24, (s * 0.5, 0, 2.6), 32, 16, fur)
        sphere(0.13, (s * 0.5, -0.12, 2.6), 24, 12, muz).scale = (1, 0.5, 1)
        a = sphere(0.28, (s * 0.85, -0.2, 1.25), 32, 16, fur); a.scale = (0.8, 0.8, 1.4); a.rotation_euler = (0.4, s * 0.6, 0)
        l = sphere(0.35, (s * 0.45, -0.4, 0.25), 32, 16, fur); l.scale = (0.85, 1.3, 0.75)
        sphere(0.2, (s * 0.45, -0.82, 0.25), 24, 12, muz).scale = (1, 0.3, 1)
    # silk bow + heart
    silk = pbr('silk', (0.75, 0.02, 0.1), rough=0.25, sheen=0.8, coat=0.4)
    for s in (-1, 1):
        w = sphere(0.18, (s * 0.2, -0.5, 1.6), 24, 12, silk); w.scale = (1.3, 0.5, 0.8)
    sphere(0.08, (0, -0.56, 1.6), 16, 8, silk)
    heart(0.35, 0.18, pbr('th', (0.8, 0.02, 0.1), rough=0.2, coat=1), (0, -0.85, 0.95), (0, 0, 0))


@gift(view=(-12, 14))
def coffee():
    k = M()
    cup = pbr('porc', (0.97, 0.96, 0.94), rough=0.12, coat=1.0, sss=0.2)
    revolve([(0, 0), (0.4, 0), (0.45, 0.05), (0.62, 0.8), (0.65, 0.85), (0.6, 0.85), (0.42, 0.1), (0, 0.1)], cup, 96)
    revolve([(0.0, 0.7), (0.58, 0.7), (0.0, 0.7)], pbr('chai', (0.35, 0.16, 0.06), rough=0.08, coat=1), 96)
    torus(0.63, 0.015, (0, 0, 0.82), k.gold)
    h = torus(0.2, 0.05, (0.68, 0, 0.45), cup, rot=(math.pi / 2, 0, 0))
    h.scale = (0.8, 1, 1)
    saucer = revolve([(0, -0.06), (0.95, -0.06), (1.0, 0.02), (0.96, 0.03), (0.4, -0.02), (0, -0.02)], cup, 96)
    torus(0.97, 0.012, (0, 0, 0.02), k.gold)
    steam = pbr('steam', (1, 1, 1), rough=1, trans=0.0, alpha=0.25)
    for i in range(3):
        curve_tube([Vector((-0.2 + i * 0.2, 0, 0.9)), Vector((-0.1 + i * 0.2, 0, 1.2)), Vector((-0.25 + i * 0.2, 0, 1.5)), Vector((-0.1 + i * 0.2, 0, 1.8))], 0.03, steam)


@gift(view=(-10, 10))
def kiss():
    k = M()
    lip = pbr('lips', (0.72, 0.02, 0.08), rough=0.12, coat=1.0, sss=0.4, sss_radius=(1, 0.2, 0.1))
    up = sphere(1.0, (0, 0, 0.18), 64, 32, lip); up.scale = (1.3, 0.45, 0.32)
    for s in (-1, 1):
        b = sphere(0.55, (s * 0.38, -0.05, 0.36), 48, 24, lip); b.scale = (1.2, 0.7, 0.55)
    lo_ = sphere(1.0, (0, 0, -0.22), 64, 32, lip); lo_.scale = (1.15, 0.5, 0.36)
    for i in range(6):
        a = random.Random(i + 3).uniform(0, 2 * math.pi)
        heart(0.14, 0.06, pbr('kh%d' % i, (1, 0.25, 0.45), rough=0.15, coat=1), (1.6 * math.cos(a), -0.1, 0.9 * math.sin(a) + 0.3), (0, 0, 0.3 * math.sin(a)))


@gift(view=(-10, 12))
def moon():
    k = M()
    pts = []
    for i in range(48):
        a = math.pi * 0.15 + (2 * math.pi - 0.3 * math.pi) * i / 47
        pts.append((math.cos(a), math.sin(a)))
    for i in range(47, -1, -1):
        a = math.pi * 0.15 + (2 * math.pi - 0.3 * math.pi) * i / 47
        pts.append((0.45 + 0.78 * math.cos(a) * 0.9, 0.78 * math.sin(a) * 0.98))
    pts = [(-y, x) for x, y in pts]
    c = extrude_shape([(x * 1.2, y * 1.2) for x, y in pts], 0.35, k.gold, 0.12, 'crescent')
    c.rotation_euler = (0, 0, 0)
    c.rotation_euler.y = -0.5
    st = star_mesh(k.gold, 0.2)
    st.scale = (0.32, 0.32, 0.32); st.location = (0.55, -0.1, 0.45); st.rotation_euler = (math.pi / 2, 0, 0.3)
    gem(k.diamond, 0.08, (0.55, -0.18, 0.45), (math.pi / 2, 0, 0))
    lamp = pbr('lantern_glow', (1, 0.8, 0.4), emit=(1.0, 0.7, 0.3), emit_str=4)
    for i in range(10):
        a = random.Random(i).uniform(0, 2 * math.pi)
        ico(0.03, (1.5 * math.cos(a), 0.2, 1.3 * math.sin(a)), 1, lamp)


@gift(view=(-14, 14))
def snowflake():
    k = M()
    ice = pbr('ice', (0.75, 0.9, 1.0), rough=0.02, trans=1.0, ior=1.31, disp=0.02)
    for i in range(6):
        a = math.pi / 3 * i
        arm = cube((0.08, 0.08, 1.0), (0.5 * math.sin(a), 0, 0.5 * math.cos(a)), ice, 0.02, rot=(0, a, 0))
        for j, d in enumerate((0.45, 0.7)):
            for s in (-1, 1):
                br = cube((0.05, 0.05, 0.28 - j * 0.08), (d * math.sin(a) + 0.12 * math.sin(a + s * 0.9), 0, d * math.cos(a) + 0.12 * math.cos(a + s * 0.9)), ice, 0.01, rot=(0, a + s * 0.9, 0))
        gem(k.diamond, 0.06, (1.02 * math.sin(a), 0, 1.02 * math.cos(a)), (math.pi / 2, 0, 0))
    gem(k.diamond, 0.18, (0, 0, 0), (math.pi / 2, 0, 0))


@gift(view=(-14, 14))
def firework():
    k = M()
    rnd = random.Random(3)
    cols = [(1.0, 0.3, 0.2), (1.0, 0.8, 0.2), (0.3, 0.7, 1.0), (1.0, 0.4, 0.8)]
    for i in range(70):
        u, v = rnd.uniform(-1, 1), rnd.uniform(0, 2 * math.pi)
        d = Vector((math.sqrt(1 - u * u) * math.cos(v), math.sqrt(1 - u * u) * math.sin(v), u))
        c = cols[i % 4]
        m = pbr('fw%d' % i, c, emit=c, emit_str=3)
        curve_tube([d * 0.3 + Vector((0, 0, 1.6)), d * 1.2 + Vector((0, 0, 1.6)) - Vector((0, 0, 0.1))], 0.015, m)
        ico(0.04, d * 1.25 + Vector((0, 0, 1.5)), 1, m)
    tube = pbr('fwt', (0.75, 0.05, 0.1), rough=0.3, coat=1)
    cyl(0.18, 0.9, (0, 0, -0.1), 32, tube)
    cyl(0.19, 0.08, (0, 0, 0.2), 32, k.gold)
    cone(0.2, 0.0, 0.25, (0, 0, 0.47), m=k.gold)


def _wing(k, m, span, chord, s):
    pts = []
    n = 9
    for i in range(n):
        t = i / (n - 1)
        pts.append((t * span, chord * (1 - t) * 0.5 + 0.12 * math.sin(t * math.pi)))
    for i in range(n - 1, -1, -1):
        t = i / (n - 1)
        pts.append((t * span, -chord * (1 - t * 0.7) * 0.5 - 0.25 * t))
    w = extrude_shape(pts, 0.05, m, 0.02, 'wing')
    return w


@gift(view=(-18, 18))
def falcon():
    k = M()
    body = pbr('feather', (0.85, 0.6, 0.25), rough=0.3, metal=0.8, sheen=0.4)
    micro_bump(body, 60, 0.15, 'wave')
    b = sphere(0.55, (0, 0, 0.9), 48, 24, body); b.scale = (0.75, 0.7, 1.15)
    h = sphere(0.32, (0, -0.15, 1.6), 48, 24, body)
    beak = cone(0.1, 0.0, 0.3, (0, -0.48, 1.55), m=k.gold, rot=(math.pi / 2 + 0.6, 0, 0))
    for s in (-1, 1):
        sphere(0.06, (s * 0.15, -0.36, 1.66), 16, 8, pbr('eye', (0.9, 0.6, 0.05), rough=0.05, coat=1))
        for j in range(6):
            fe = cube((1.6 - j * 0.18, 0.04, 0.22), m=body, bevel=0.03)
            fe.location = (s * (0.35 + (1.6 - j * 0.18) / 2), 0.05, 1.25 - j * 0.12)
            fe.rotation_euler = (0, s * (0.5 + j * 0.08), 0)
    for j in range(5):
        t = cube((0.14, 0.04, 0.7), (0.1 * (j - 2), 0.15, 0.1), body, 0.03, rot=(0.3, 0.15 * (j - 2), 0))
    perch = revolve([(0, 0), (0.12, 0), (0.12, 0.02), (0, 0.02)], k.gold, 32)
    cyl(0.07, 1.6, (0, -0.1, 0.32), 32, k.gold, (0, math.pi / 2, 0))


@gift(view=(-24, 16))
def phoenix():
    k = M()
    fire = [pbr('ph%d' % i, c, rough=0.25, metal=0.5, emit=c, emit_str=e) for i, (c, e) in enumerate((((1.0, 0.35, 0.05), 3), ((1.0, 0.7, 0.1), 4), ((0.9, 0.1, 0.05), 2)))]
    b = sphere(0.5, (0, 0, 1.0), 48, 24, fire[0]); b.scale = (0.7, 0.65, 1.2)
    sphere(0.28, (0, -0.15, 1.75), 32, 16, fire[1])
    cone(0.08, 0.0, 0.3, (0, -0.42, 1.7), m=k.gold, rot=(math.pi / 2 + 0.5, 0, 0))
    for s in (-1, 1):
        for j in range(8):
            fe = cube((1.9 - j * 0.15, 0.04, 0.2), m=fire[j % 3], bevel=0.03)
            fe.location = (s * (0.3 + (1.9 - j * 0.15) / 2), 0.05, 1.5 - j * 0.1)
            fe.rotation_euler = (0, s * (-0.4 + j * 0.16), 0)
    for j in range(7):
        pts = [Vector((0, 0.2, 0.6)), Vector((0.25 * (j - 3), 0.5, 0.0)), Vector((0.45 * (j - 3), 0.6, -0.8))]
        curve_tube(pts, 0.05, fire[j % 3])
        ico(0.09, (0.45 * (j - 3), 0.6, -0.85), 2, fire[1])
    for i in range(5):
        cone(0.04, 0.0, 0.3, (0.08 * (i - 2), -0.05, 2.05 + 0.05 * (2 - abs(i - 2))), m=fire[1])


@gift(view=(-18, 22))
def dragon():
    k = M()
    jade = pbr('jade', (0.05, 0.45, 0.25), rough=0.15, coat=1.0, sss=0.6, sss_radius=(0.2, 1, 0.5), trans=0.15)
    micro_bump(jade, 50, 0.2, 'voronoi')
    pts = []
    for i in range(40):
        t = i / 39
        a = t * 3.4 * math.pi
        pts.append(Vector((1.0 * math.cos(a) * (1 - 0.3 * t), 1.0 * math.sin(a) * (1 - 0.3 * t), 0.2 + 2.0 * t)))
    body = curve_tube(pts, 0.22, jade, 64)
    body.data.bevel_mode = 'ROUND'
    tp = body.data.splines[0].bezier_points
    for i, bp in enumerate(tp):
        bp.radius = 0.4 + 0.8 * math.sin(math.pi * i / (len(tp) - 1)) if i < len(tp) - 1 else 1.0
    head_c = pts[-1]
    h = sphere(0.38, head_c + Vector((0, -0.2, 0.15)), 48, 24, jade); h.scale = (0.8, 1.3, 0.75)
    sn = sphere(0.22, head_c + Vector((0, -0.62, 0.1)), 32, 16, jade); sn.scale = (0.9, 1.2, 0.7)
    for s in (-1, 1):
        sphere(0.07, head_c + Vector((s * 0.2, -0.38, 0.32)), 16, 8, pbr('deye', (1, 0.75, 0.1), emit=(1, 0.6, 0.1), emit_str=3))
        horn = cone(0.07, 0.0, 0.6, head_c + Vector((s * 0.18, 0.15, 0.5)), m=k.gold, rot=(-0.7, s * 0.3, 0))
        curve_tube([head_c + Vector((s * 0.15, -0.75, 0.05)), head_c + Vector((s * 0.6, -0.9, -0.1)), head_c + Vector((s * 0.9, -0.7, -0.4))], 0.02, k.gold)
    for i in range(3, 38, 2):
        p = pts[i]
        n = Vector((p.x, p.y, 0)).normalized()
        sp = cone(0.08, 0.0, 0.3, p + n * 0.15 + Vector((0, 0, 0.25)), m=k.gold)
    gem(pbr('pearl_orb', (1, 0.95, 0.85), rough=0.1, coat=1, emit=(1, 0.9, 0.6), emit_str=1.5), 0.3, head_c + Vector((0, -1.2, -0.1)))


# ------------------------------------------------------------------ run
def run(name):
    studio(int(os.environ.get('SIZE', '512')))
    G[name]()
    (yaw, elev), kw = VIEW[name]
    shoot(name, yaw, elev, **kw)


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    names = list(G) if not args or args == ['all'] else args
    for n in names:
        try:
            run(n)
        except Exception as e:
            import traceback
            traceback.print_exc()
            print('FAILED', n, e, flush=True)

"""Store art: avatar frames (front view, transparent middle for the photo) and crowns worn over the avatar.

    OUT=out SAMPLES=64 SIZE=384 python3 store_art.py all       # out/gift_frame_<id>.png, out/gift_crown_<id>.png

Frames use a fixed orthographic camera so every frame lines up the same way in the app:
the image is 3.2 units wide and the photo circle is 2.0 units (62.5% of the image), centred.
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from lib import link, sphere, ico, cyl, cone, cube, torus, revolve
from studio import studio, pbr, M, shoot, softbox, noise_rough
from gifts2 import gem, cabochon, curve_tube, rose_head
from assets import star_mesh
from lib import OUT

A = {}
FRAME_SCALE = 3.2   # world units across the image
R = 1.1             # ring centre radius; inner edge ~1.0 = the photo


def art(fn):
    A[fn.__name__] = fn
    return fn


def P(a, r=R, y=0.0):
    """point on the frame circle (XZ plane, facing the camera at -Y)"""
    return Vector((r * math.cos(a), y, r * math.sin(a)))


def outward(o, a):
    """turn an object whose axis is +Z so it points away from the centre at angle a"""
    o.rotation_euler = (0, math.pi / 2 - a, 0)
    return o


FACE = (math.pi / 2, 0, 0)  # brilliant table towards the camera


def band(m, r=0.1, bead_m=None, bead_r=0.035, n=56):
    torus(R, r, (0, 0, 0), m, rot=FACE, maj=160, mino=32)
    torus(R - r - 0.01, 0.022, (0, -0.02, 0), m, rot=FACE, maj=160, mino=12)
    torus(R + r + 0.01, 0.022, (0, -0.02, 0), m, rot=FACE, maj=160, mino=12)
    if bead_m:
        for i in range(n):
            a = 2 * math.pi * i / n
            sphere(bead_r, P(a, R, -r * 0.9), 16, 8, bead_m)


def frame_camera():
    sc = bpy.context.scene
    cd = bpy.data.cameras.new('cam')
    cd.type = 'ORTHO'
    cd.ortho_scale = FRAME_SCALE
    cam = link(bpy.data.objects.new('cam', cd))
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    sc.camera = cam
    softbox((-3.5, -6, 4.5), (0, 0, 0), 900, 4, (1.0, 0.93, 0.82))
    softbox((5, -5, -0.5), (0, 0, 0), 380, 5, (0.82, 0.88, 1.0))
    softbox((0, 5, 5), (0, 0, 0), 900, 2, (1, 0.95, 0.85))
    softbox((-5, 3, -2), (0, 0, 0), 600, 2, (1, 1, 1))
    softbox((0, -6, 7), (0, 0, 0), 300, 1, (1, 1, 1), sx=7, sy=0.6)


def render_frame(name):
    frame_camera()
    sc = bpy.context.scene
    os.makedirs(OUT, exist_ok=True)
    sc.render.filepath = os.path.join(OUT, 'gift_frame_' + name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered frame', name, flush=True)


# ================================================================== frames
@art
def royal():
    k = M()
    ruby, sap = k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75))
    band(k.gold, 0.1, k.pearl)
    for i in range(12):
        a = 2 * math.pi * i / 12 + math.pi / 12
        cabochon(ruby if i % 2 else sap, 0.075, P(a, R, -0.1), (0, -1, 0))
    # small crown on top
    top = math.pi / 2
    base = P(top, R + 0.12, 0)
    revolve([(0.32, 0), (0.34, 0.02), (0.34, 0.14), (0.3, 0.16), (0.3, 0.02)], k.gold, 96).location = base + Vector((0, 0, -0.02))
    for j in range(5):
        x = -0.26 + j * 0.13
        h = 0.28 if j % 2 == 0 else 0.2
        sp = cone(0.06, 0.0, h, base + Vector((x, -0.05, 0.14 + h / 2)), m=k.gold, verts=24)
        sphere(0.035, base + Vector((x, -0.05, 0.16 + h)), 16, 8, k.pearl)
    gem(ruby, 0.07, base + Vector((0, -0.34, 0.08)), FACE)
    # big jewel at the bottom
    gem(k.diamond, 0.12, P(-math.pi / 2, R + 0.02, -0.12), FACE)


@art
def diamond():
    k = M()
    band(k.silver, 0.11)
    for i in range(30):
        a = 2 * math.pi * i / 30
        gem(k.diamond, 0.07, P(a, R, -0.1), FACE)
    for i in range(30):
        a = 2 * math.pi * i / 30 + math.pi / 30
        gem(k.diamond, 0.035, P(a, R + 0.13, -0.05), FACE)
    for s in (math.pi / 2, -math.pi / 2):
        gem(k.diamond, 0.17, P(s, R + 0.05, -0.16), FACE)


@art
def laurel():
    k = M()
    emer = k.gem((0.02, 0.55, 0.2))
    leafm = pbr('leafgold', (0.95, 0.75, 0.3), rough=0.2, metal=1.0)
    green = pbr('leafgreen', (0.02, 0.38, 0.12), rough=0.15, coat=1.0)
    torus(R, 0.05, (0, 0, 0), k.gold, rot=FACE, maj=160, mino=24)
    for side in (-1, 1):
        for i in range(16):
            t = i / 15
            a = -math.pi / 2 + side * (0.25 + t * 2.6)
            for off in (-1, 1):
                l = sphere(0.14, P(a, R + off * 0.1, -0.06), 24, 12, green if (i + (off > 0)) % 2 else leafm)
                l.scale = (0.45, 0.12, 1)
                tang = a + side * math.pi / 2
                l.rotation_euler = (0, math.pi / 2 - (a + off * side * 0.6) - math.pi / 2, 0)
        sphere(0.05, P(-math.pi / 2 + side * 0.25, R, -0.1), 16, 8, k.gold)
    gem(emer, 0.14, P(-math.pi / 2, R, -0.14), FACE)
    gem(emer, 0.09, P(math.pi / 2, R, -0.12), FACE)


@art
def rose():
    k = M()
    pink = k.gem((0.95, 0.25, 0.5))
    band(k.rose_gold, 0.09, k.pearl, 0.03, 64)
    from mathutils import Matrix
    for (a, sz) in ((-math.pi * 0.62, 0.42), (-math.pi * 0.5, 0.5), (-math.pi * 0.38, 0.42), (math.pi * 0.25, 0.36), (math.pi * 0.37, 0.3)):
        c = P(a, R + 0.02, -0.15)
        before = set(bpy.context.scene.objects)
        rose_head(k, c, sz, (0.75, 0.04, 0.22))
        rot = Matrix.Translation(c) @ Matrix.Rotation(math.pi / 2, 4, 'X') @ Matrix.Translation(-c)
        for o in set(bpy.context.scene.objects) - before:
            o.matrix_world = rot @ o.matrix_world
    for i in range(10):
        a = 2 * math.pi * i / 10
        cabochon(pink, 0.06, P(a, R, -0.09), (0, -1, 0))


@art
def angel():
    k = M()
    white = pbr('feather', (0.95, 0.94, 0.92), rough=0.45, sheen=0.8, sss=0.2)
    band(k.gold, 0.08, k.pearl, 0.03, 48)
    for side in (-1, 1):
        for row, (n, ln, spread) in enumerate(((8, 0.2, 1.5), (7, 0.17, 1.25), (6, 0.13, 1.0))):
            for i in range(n):
                t = i / max(n - 1, 1)
                a0 = math.pi * 0.42 - t * spread
                a = a0 if side > 0 else math.pi - a0
                L = ln * (1.25 - 0.5 * t)
                c = P(a, R + 0.13 + L, 0.06 - row * 0.02)
                f = sphere(1, c, 24, 12, white)
                f.scale = (0.055 + 0.01 * row, 0.02, L)
                f.rotation_euler = (0, math.pi / 2 - a - side * (0.25 + 0.15 * row), 0)
    halo = torus(0.3, 0.03, (0, 0.1, R + 0.24), k.gold, rot=(math.pi / 2 - 0.35, 0, 0), maj=96, mino=16)
    gem(k.diamond, 0.12, P(-math.pi / 2, R, -0.12), FACE)


@art
def fire():
    k = M()
    iron = noise_rough(pbr('iron', (0.08, 0.07, 0.07), rough=0.35, metal=1.0), 0.25, 0.45)
    flame_o = pbr('flame_o', (1.0, 0.35, 0.02), rough=0.3, emit=(1.0, 0.32, 0.02), emit_str=6)
    flame_y = pbr('flame_y', (1.0, 0.8, 0.1), rough=0.3, emit=(1.0, 0.75, 0.1), emit_str=8)
    band(iron, 0.1)
    rnd = random.Random(4)
    for i in range(26):
        a = -0.35 + (math.pi + 0.7) * i / 25
        h = 0.28 + 0.3 * math.sin(math.pi * i / 25) + rnd.uniform(0, 0.12)
        f = cone(0.09, 0.0, h, P(a, R + 0.1 + h / 2, 0.02), m=flame_o, verts=24)
        outward(f, a + rnd.uniform(-0.12, 0.12))
        f2 = cone(0.05, 0.0, h * 0.6, P(a, R + 0.08 + h * 0.3, -0.05), m=flame_y, verts=16)
        outward(f2, a)
    for i in range(14):
        a = 2 * math.pi * i / 14
        cabochon(k.gem((0.9, 0.2, 0.02)), 0.06, P(a, R, -0.1), (0, -1, 0))


@art
def ice():
    k = M()
    ice_m = pbr('ice', (0.75, 0.92, 1.0), rough=0.03, trans=1.0, ior=1.31)
    frost = pbr('frost', (0.85, 0.95, 1.0), rough=0.25, metal=0.6, coat=1.0)
    band(frost, 0.09)
    rnd = random.Random(9)
    for i in range(36):
        a = 2 * math.pi * i / 36
        h = rnd.uniform(0.15, 0.42) * (1.4 if i % 6 == 0 else 1)
        s = cone(0.07, 0.0, h, P(a, R + 0.08 + h / 2, -0.02), m=ice_m, verts=6)
        outward(s, a + rnd.uniform(-0.15, 0.15))
    for i in range(12):
        a = 2 * math.pi * i / 12
        gem(k.gem((0.4, 0.75, 1.0)), 0.06, P(a, R, -0.1), FACE)


@art
def galaxy():
    k = M()
    cosmic = pbr('cosmic', (0.25, 0.08, 0.6), rough=0.15, metal=1.0, coat=1.0)
    star_m = pbr('star', (1, 0.9, 0.6), rough=0.2, emit=(1, 0.85, 0.5), emit_str=5)
    cyan = pbr('planet', (0.1, 0.8, 1.0), rough=0.2, coat=1.0, emit=(0.1, 0.6, 1.0), emit_str=1.2)
    band(cosmic, 0.1, k.silver, 0.03, 48)
    rnd = random.Random(2)
    for i in range(14):
        a = rnd.uniform(0, 2 * math.pi)
        s = star_mesh(star_m, 0.25)
        s.scale = [rnd.uniform(0.05, 0.11)] * 3
        s.location = P(a, R + rnd.uniform(0.08, 0.32), -0.15)
        s.rotation_euler = (math.pi / 2, 0, 0)
    pl = sphere(0.18, P(math.pi * 0.3, R + 0.22, -0.1), 48, 24, cyan)
    torus(0.28, 0.02, pl.location, k.gold, rot=(math.pi / 2 - 0.5, 0.3, 0), maj=96, mino=12)
    sphere(0.12, P(-math.pi * 0.7, R + 0.18, -0.1), 48, 24, pbr('planet2', (1.0, 0.4, 0.6), rough=0.25, coat=1.0))
    gem(k.diamond, 0.12, P(-math.pi / 2, R, -0.12), FACE)


# ================================================================== premium frames (bought with diamonds)
def wing(side, m, rows=((9, 0.26, 1.6), (8, 0.21, 1.35), (7, 0.16, 1.1)), base=0.14, tip=None):
    """a feathered wing fanning out of the ring on one side"""
    for row, (n, ln, spread) in enumerate(rows):
        for i in range(n):
            t = i / max(n - 1, 1)
            a0 = math.pi * 0.36 - t * spread
            a = a0 if side > 0 else math.pi - a0
            L = ln * (1.3 - 0.55 * t)
            c = P(a, R + base + L, 0.08 - row * 0.03)
            f = sphere(1, c, 24, 12, tip if (tip and row == 0) else m)
            f.scale = (0.06 + 0.012 * row, 0.022, L)
            f.rotation_euler = (0, math.pi / 2 - a - side * (0.3 + 0.12 * row), 0)


def mini_crown(k, base, metal, gem_m, w=0.36):
    revolve([(w, 0), (w + 0.02, 0.02), (w + 0.02, 0.15), (w - 0.02, 0.17), (w - 0.02, 0.02)], metal, 96).location = base + Vector((0, 0, -0.02))
    for j in range(5):
        x = -w * 0.8 + j * w * 0.4
        h = 0.3 if j % 2 == 0 else 0.22
        cone(0.065, 0.0, h, base + Vector((x, -0.05, 0.15 + h / 2)), m=metal, verts=24)
        sphere(0.04, base + Vector((x, -0.05, 0.17 + h)), 16, 8, k.pearl)
    gem(gem_m, 0.08, base + Vector((0, -w - 0.02, 0.08)), FACE)


@art
def pinferno():
    k = M()
    obs = pbr('obsidian', (0.02, 0.015, 0.015), rough=0.12, coat=1.0, metal=0.4)
    lava = pbr('lava', (0.9, 0.2, 0.01), rough=0.4, emit=(1.0, 0.22, 0.01), emit_str=2.5)
    hot = pbr('hot', (1.0, 0.55, 0.05), rough=0.3, emit=(1.0, 0.5, 0.05), emit_str=3.5)
    torus(R, 0.13, (0, 0, 0), obs, rot=FACE, maj=160, mino=32)
    torus(R, 0.03, (0, -0.12, 0), lava, rot=FACE, maj=160, mino=12)
    for side in (-1, 1):
        wing(side, lava, tip=hot)
    rnd = random.Random(5)
    for i in range(14):
        a = math.pi / 2 + (i - 6.5) * 0.12
        h = 0.25 + 0.25 * math.cos((i - 6.5) / 6.5 * math.pi / 2) + rnd.uniform(0, 0.08)
        f = cone(0.07, 0.0, h, P(a, R + 0.12 + h / 2, 0.0), m=hot if i % 2 else lava, verts=20)
        outward(f, a)
    gem(k.gem((0.9, 0.12, 0.02)), 0.18, P(-math.pi / 2, R + 0.02, -0.18), FACE)
    for i in range(12):
        cabochon(k.gem((1.0, 0.45, 0.05)), 0.05, P(2 * math.pi * i / 12, R, -0.13), (0, -1, 0))


@art
def pcelestial():
    k = M()
    plat = k.silver
    glow = pbr('starglow', (0.6, 0.85, 1.0), rough=0.05, trans=0.6, ior=1.5, emit=(0.4, 0.75, 1.0), emit_str=4)
    moonm = pbr('moon', (1.0, 0.86, 0.5), rough=0.3, emit=(1.0, 0.82, 0.45), emit_str=2.5)
    star_m = pbr('star2', (1, 0.95, 0.8), rough=0.2, emit=(1, 0.9, 0.7), emit_str=6)
    band(plat, 0.09, k.diamond, 0.03, 60)
    torus(R + 0.2, 0.014, (0, 0.02, 0), k.gold, rot=FACE, maj=160, mino=8)
    torus(R + 0.34, 0.01, (0, 0.02, 0), plat, rot=FACE, maj=160, mino=8)
    rnd = random.Random(11)
    for i in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        sphere(rnd.uniform(0.05, 0.1), P(a, R + rnd.uniform(0.18, 0.4), -0.12), 32, 16, glow)
    for i in range(16):
        a = rnd.uniform(0, 2 * math.pi)
        st = star_mesh(star_m, 0.25)
        st.scale = [rnd.uniform(0.05, 0.1)] * 3
        st.location = P(a, R + rnd.uniform(0.12, 0.42), -0.15)
        st.rotation_euler = (math.pi / 2, 0, 0)
    m1 = sphere(0.26, P(math.pi * 0.72, R + 0.2, -0.1), 48, 24, moonm)
    cut = sphere(0.22, m1.location + Vector((0.12, -0.08, 0.06)), 48, 24, pbr('night', (0.01, 0.02, 0.06), rough=0.6))
    gem(k.gem((0.3, 0.6, 1.0)), 0.15, P(-math.pi / 2, R, -0.15), FACE)


@art
def pimperial():
    k = M()
    ruby = k.gem((0.8, 0.02, 0.05))
    torus(R, 0.13, (0, 0, 0), k.gold, rot=FACE, maj=160, mino=32)
    torus(R + 0.15, 0.03, (0, -0.03, 0), k.gold, rot=FACE, maj=160, mino=12)
    torus(R - 0.15, 0.03, (0, -0.03, 0), k.gold, rot=FACE, maj=160, mino=12)
    for i in range(40):
        gem(k.diamond, 0.045, P(2 * math.pi * i / 40, R, -0.12), FACE)
    for side in (-1, 1):
        wing(side, k.gold, tip=k.gold_satin)
    mini_crown(k, P(math.pi / 2, R + 0.16, 0), k.gold, ruby, 0.42)
    # pendant
    gem(ruby, 0.22, P(-math.pi / 2, R + 0.12, -0.18), FACE)
    for j in range(5):
        sphere(0.045, P(-math.pi / 2, R + 0.38 + j * 0.0, -0.1) + Vector((0, 0, -0.1 * j)), 16, 8, k.pearl) if False else None
    for j, off in enumerate((-0.18, -0.09, 0.09, 0.18)):
        sphere(0.045, P(-math.pi / 2 + off, R + 0.2, -0.1), 16, 8, k.pearl)


@art
def pdragon():
    k = M()
    scale_m = noise_rough(pbr('dragongold', (1.0, 0.68, 0.22), rough=0.22, metal=1.0), 0.15, 0.4)
    belly = pbr('belly', (0.85, 0.12, 0.05), rough=0.3, coat=0.8)
    eye = pbr('eye', (1.0, 0.2, 0.0), rough=0.1, emit=(1.0, 0.25, 0.0), emit_str=10)
    torus(R, 0.07, (0, 0, 0), k.gold, rot=FACE, maj=160, mino=24)
    # the body coils around the ring, weaving in front and behind
    pts = []
    for i in range(41):
        a = -math.pi / 2 - 0.3 + i * (2 * math.pi - 0.2) / 40
        r = R + 0.07 + 0.03 * math.sin(i * 0.9)
        pts.append(Vector((r * math.cos(a), -0.14 * math.cos(i * 0.9), r * math.sin(a))))
    curve_tube(pts, 0.11, scale_m)
    for i in range(1, 40, 2):
        a = -math.pi / 2 - 0.3 + i * (2 * math.pi - 0.2) / 40
        sp = cone(0.05, 0.0, 0.16, P(a, R + 0.18, -0.12 * math.cos(i * 0.9)), m=belly, verts=12)
        outward(sp, a)
    # head at the top right, looking out
    ha = math.pi * 0.28
    head = sphere(0.22, P(ha, R + 0.08, -0.12), 48, 24, scale_m)
    head.scale = (1.25, 0.85, 0.85)
    head.rotation_euler = (0, -ha, 0)
    snout = sphere(0.14, P(ha - 0.12, R + 0.3, -0.14), 32, 16, scale_m)
    snout.scale = (1.3, 0.8, 0.7)
    for s in (-1, 1):
        sphere(0.045, P(ha + 0.02 * s, R + 0.12, -0.32) + Vector((0, 0, 0.06 * s)), 16, 8, eye)
        h = cone(0.05, 0.0, 0.34, P(ha + 0.12 + 0.06 * s, R + 0.2, -0.05), m=k.pearl, verts=16)
        outward(h, ha + 0.5 + 0.25 * s)
    gem(k.gem((0.05, 0.6, 0.25)), 0.16, P(-math.pi / 2, R, -0.16), FACE)


# ================================================================== premium crowns
def _p_emperor():
    k = M()
    crown_build(k.gold, [k.gem((0.8, 0.02, 0.05)), k.diamond, k.gem((0.05, 0.15, 0.8)), k.gem((0.05, 0.6, 0.2))], k.red_velvet, k.diamond, tall=True)
    for i in range(16):
        a = 2 * math.pi * i / 16
        gem(k.diamond, 0.05, (1.09 * math.cos(a), 1.09 * math.sin(a), 0.08), (math.pi / 2, 0, a + math.pi / 2))
        gem(k.diamond, 0.05, (1.09 * math.cos(a), 1.09 * math.sin(a), 0.58), (math.pi / 2, 0, a + math.pi / 2))
    gem(k.gem((0.8, 0.02, 0.05)), 0.24, (0, 0, 2.05), (0, 0, 0))


def _p_tiara():
    k = M()
    # a diamond tiara: a front arc of brilliants rising to a peak
    revolve([(1.0, 0), (1.04, 0.02), (1.04, 0.12), (1.0, 0.14)], k.silver, 128)
    for i in range(23):
        t = (i - 11) / 11
        a = -math.pi / 2 + t * 1.25
        h = 0.25 + 0.75 * (1 - abs(t)) ** 1.6
        base = Vector((1.02 * math.cos(a), 1.02 * math.sin(a), 0.14))
        for j in range(max(1, int(h / 0.16))):
            gem(k.diamond, 0.09 if j == 0 else 0.07, base + Vector((0, 0, 0.1 + j * 0.16)), (math.pi / 2, 0, a + math.pi / 2))
    gem(k.gem((0.3, 0.6, 1.0)), 0.2, (0, -1.06, 1.15), (math.pi / 2, 0, 0))
    for s in (-1, 1):
        gem(k.gem((0.3, 0.6, 1.0)), 0.12, (s * 0.55, -0.9, 0.72), (math.pi / 2, 0, -s * 0.5))


def _p_dragon():
    k = M()
    obs = pbr('obsidian2', (0.02, 0.015, 0.015), rough=0.12, coat=1.0, metal=0.4)
    revolve([(1.0, 0.0), (1.08, 0.04), (1.08, 0.55), (1.0, 0.6), (0.96, 0.05)], obs, 128)
    torus(1.06, 0.035, (0, 0, 0.05), k.gold, maj=128, mino=12)
    torus(1.06, 0.035, (0, 0, 0.55), k.gold, maj=128, mino=12)
    for i in range(9):
        a = 2 * math.pi * i / 9
        p = Vector((1.0 * math.cos(a), 1.0 * math.sin(a), 0.55))
        h = 1.0 if i % 3 == 0 else 0.7
        hn = cone(0.14, 0.0, h, p + Vector((0, 0, h / 2)), m=k.gold if i % 3 == 0 else obs, verts=16)
        hn.rotation_euler = (math.cos(a) * -0.35, math.sin(a) * 0.35, 0) if False else (-0.35 * math.sin(a), 0.35 * math.cos(a), 0)
        cabochon(k.gem((0.85, 0.08, 0.02)), 0.09, Vector((1.08 * math.cos(a), 1.08 * math.sin(a), 0.3)), (math.cos(a), math.sin(a), 0))
    gem(k.gem((0.85, 0.08, 0.02)), 0.2, (0, -1.12, 0.3), (math.pi / 2, 0, 0))


def _p_celestial():
    k = M()
    glow = pbr('cglow', (0.6, 0.85, 1.0), rough=0.05, trans=0.5, ior=1.5, emit=(0.4, 0.75, 1.0), emit_str=4)
    crown_build(k.silver, [k.gem((0.3, 0.6, 1.0)), k.diamond], pbr('nightvelvet', (0.0, 0.01, 0.06), rough=0.9, sheen=0.7, sheen_tint=(0.5, 0.7, 1)), glow)
    torus(0.9, 0.03, (0, 0, 2.05), k.gold, rot=(0.25, 0, 0), maj=128, mino=12)
    for i in range(8):
        a = 2 * math.pi * i / 8
        sphere(0.06, (0.9 * math.cos(a), 0.9 * math.sin(a) * math.cos(0.25), 2.05 + 0.9 * math.sin(a) * math.sin(0.25)), 24, 12, glow)




# ================================================================== crowns (worn on the avatar)
def crown_build(metal, gems, cap_m, pearl=None, tall=False):
    k = M()
    pearl = pearl or k.pearl
    revolve([(1.0, 0.0), (1.06, 0.02), (1.08, 0.1), (1.04, 0.14), (1.05, 0.5), (1.09, 0.55), (1.08, 0.64), (1.0, 0.66), (0.96, 0.6), (0.96, 0.05)], metal, 128)
    cap = sphere(0.98, (0, 0, 0.62), 64, 32, cap_m)
    cap.scale = (1, 1, 0.78)
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        p = Vector((1.075 * math.cos(a), 1.075 * math.sin(a), 0.33))
        cabochon(gems[i % len(gems)], 0.12 if i % 2 == 0 else 0.08, p, (math.cos(a), math.sin(a), 0))
    n = 10 if tall else 8
    for i in range(n):
        a = 2 * math.pi * i / n
        h = (1.0 if i % 2 == 0 else 0.7) * (1.25 if tall else 1)
        p = Vector((1.0 * math.cos(a), 1.0 * math.sin(a), 0.64))
        sp = cone(0.16, 0.02, h, p + Vector((0, 0, h / 2)), m=metal, verts=4)
        sp.rotation_euler = (0, 0, a + math.pi / 4)
        sp.scale = (1, 0.35, 1)
        sphere(0.075, p + Vector((0, 0, h + 0.04)), 24, 12, pearl)
    sphere(0.17, (0, 0, 1.55 if tall else 1.45), 48, 24, metal)
    cube((0.06, 0.06, 0.36), (0, 0, (1.55 if tall else 1.45) + 0.28), metal, 0.015)
    cube((0.24, 0.06, 0.06), (0, 0, (1.55 if tall else 1.45) + 0.32), metal, 0.015)
    gem(k.diamond, 0.16, (0, -1.1, 0.33), (math.pi / 2, 0, 0))


def crown_art(name, fn):
    def run():
        fn()
    run.__name__ = 'crown_' + name
    A['crown_' + name] = run


def _gold_ruby():
    k = M()
    crown_build(k.gold, [k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75))], k.red_velvet)


def _silver_diamond():
    k = M()
    crown_build(k.silver, [k.diamond, k.gem((0.6, 0.8, 1.0))], pbr('blue_velvet', (0.0, 0.02, 0.12), rough=0.92, sheen=0.6, sheen_tint=(0.5, 0.6, 1)), k.diamond)


def _emerald():
    k = M()
    crown_build(k.gold, [k.gem((0.02, 0.55, 0.2)), k.gem((0.9, 0.75, 0.1))], pbr('green_velvet', (0.0, 0.08, 0.02), rough=0.92, sheen=0.6, sheen_tint=(0.5, 1, 0.6)))


def _rose():
    k = M()
    crown_build(k.rose_gold, [k.gem((0.95, 0.25, 0.5)), k.diamond], pbr('pink_velvet', (0.35, 0.02, 0.12), rough=0.9, sheen=0.7, sheen_tint=(1, 0.6, 0.8)))


def _onyx():
    k = M()
    onyx = pbr('onyx', (0.015, 0.015, 0.02), rough=0.08, coat=1.0, metal=0.3)
    crown_build(onyx, [k.gold and k.gem((0.9, 0.6, 0.05)), k.gem((0.75, 0.02, 0.06))], k.red_velvet, k.gold)


def _imperial():
    k = M()
    crown_build(k.gold, [k.gem((0.35, 0.05, 0.75)), k.diamond], k.purple_velvet, k.diamond, tall=True)


for _n, _f in (('gold', _gold_ruby), ('silver', _silver_diamond), ('emerald', _emerald), ('rose', _rose), ('onyx', _onyx), ('imperial', _imperial)):
    crown_art(_n, _f)

for _n, _f in (('pemperor', _p_emperor), ('ptiara', _p_tiara), ('pdragon', _p_dragon), ('pcelestial', _p_celestial)):
    crown_art(_n, _f)


def run(name):
    studio(int(os.environ.get('SIZE', '384')))
    A[name]()
    if name.startswith('crown_'):
        shoot(name, -10, 12)
    else:
        render_frame(name)


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    names = list(A) if not args or args == ['all'] else args
    for n in names:
        try:
            run(n)
        except Exception as e:
            import traceback
            traceback.print_exc()
            print('FAILED', n, e, flush=True)

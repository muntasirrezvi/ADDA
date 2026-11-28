"""Premium art for the second casino set: card symbols, gem-slot letters, wild plates and sea creatures.

    OUT=out python3 casino_art.py all        # renders out/gift_<name>.png (same naming as gifts2 for the packer)
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from lib import link, smooth, give, sphere, ico, cyl, cone, cube, torus, bev, subsurf, text, revolve
from assets import brilliant
from studio import studio, pbr, M, shoot, micro_bump, noise_rough
from gifts2 import heart_shape, extrude_shape, curve_tube, gem, heart

A = {}
VIEW = {}


def art(view=(0, 6), **kw):
    def deco(fn):
        A[fn.__name__] = fn
        VIEW[fn.__name__] = (view, kw)
        return fn
    return deco


def letter(ch, m, size=1.6, depth=0.28):
    t = text(ch, size, depth, 0.05, m, (0, 0, 0), (math.pi / 2, 0, 0))
    return t


# ------------------------------------------------------------------ gem-slot letters (stone-gold, with a small jewel)
def _engraved(ch, jewel):
    k = M()
    gold = noise_rough(pbr('lgold', (0.95, 0.72, 0.36), rough=0.22, metal=1.0), 0.16, 0.3)
    letter(ch, gold, 1.8, 0.3)
    gem(k.gem(jewel), 0.16, (0.32, -0.25, -0.55), (math.pi / 2, 0, 0))


@art()
def slot_A(): _engraved('A', (0.8, 0.02, 0.05))
@art()
def slot_K(): _engraved('K', (0.45, 0.05, 0.75))
@art()
def slot_Q(): _engraved('Q', (0.05, 0.25, 0.8))
@art()
def slot_J(): _engraved('J', (0.05, 0.6, 0.2))


def _gem_tile(color, cut):
    k = M()
    frame = noise_rough(pbr('fgold', (1.0, 0.74, 0.3), rough=0.18, metal=1.0), 0.12, 0.24)
    plate = micro_bump(pbr('plate', (0.95, 0.62, 0.15), rough=0.35, metal=1.0), 80, 0.2, 'voronoi')
    cube((2.2, 0.2, 2.2), (0, 0.1, 0), plate, 0.08)
    for s in (-1, 1):
        cube((2.3, 0.26, 0.14), (0, 0, s * 1.08), frame, 0.04)
        cube((0.14, 0.26, 2.3), (s * 1.08, 0, 0), frame, 0.04)
    for x in (-0.95, 0.95):
        for z in (-0.95, 0.95):
            sphere(0.1, (x, -0.12, z), 16, 8, frame)
    torus(0.78, 0.07, (0, -0.1, 0), frame, rot=(math.pi / 2, 0, 0))
    stone = pbr('stone', color, rough=0.0, trans=1.0, ior=2.1, disp=0.05)
    if cut == 16:
        gem(stone, 0.7, (0, -0.35, 0), (math.pi / 2, 0, 0), 16)
    else:
        # step-cut stone: faceted prism with a flat table
        g = cyl(0.66, 0.4, (0, -0.4, 0), cut, stone, (math.pi / 2, 0, math.pi / cut))
        bev(g, 0.12, 2)
        t = cyl(0.44, 0.1, (0, -0.62, 0), cut, stone, (math.pi / 2, 0, math.pi / cut))


@art()
def slot_red(): _gem_tile((0.85, 0.02, 0.06), 16)
@art()
def slot_blue(): _gem_tile((0.05, 0.25, 0.95), 8)
@art()
def slot_green(): _gem_tile((0.02, 0.7, 0.2), 6)


@art()
def slot_wild():
    k = M()
    plate = pbr('wplate', (0.55, 0.05, 0.08), rough=0.3, coat=1.0)
    cube((2.4, 0.25, 1.3), (0, 0.1, 0), plate, 0.18)
    torus(1.0, 0.06, (0, -0.06, 0), k.gold, rot=(math.pi / 2, 0, 0)).scale = (1.22, 1, 0.62)
    t = text('WILD', 0.62, 0.12, 0.03, k.gold, (0, -0.15, 0), (math.pi / 2, 0, 0))
    for x in (-1.15, 1.15):
        gem(k.diamond, 0.14, (x, -0.1, 0), (math.pi / 2, 0, 0))


# ------------------------------------------------------------------ Super Ace cards
def _card(sym_builder, letter_ch=None, color=(0.75, 0.02, 0.06), gold_card=False):
    k = M()
    face = pbr('face', (0.97, 0.95, 0.9) if not gold_card else (1.0, 0.78, 0.35), rough=0.35 if not gold_card else 0.2,
               metal=0.0 if not gold_card else 1.0, coat=0.6)
    cube((1.7, 0.1, 2.4), (0, 0.06, 0), face, 0.16)
    edge = k.gold
    border = torus(1.0, 0.03, (0, -0.02, 0), edge, rot=(math.pi / 2, 0, 0))
    border.scale = (0.8, 1, 1.12)
    ink = pbr('ink', color, rough=0.25, coat=1.0)
    if letter_ch:
        letter(letter_ch, ink, 1.3, 0.12).location = (0, -0.1, 0.2)
        sym_builder(ink, 0.3, (0, -0.08, -0.75))
    else:
        sym_builder(ink, 0.75, (0, -0.1, 0.0))


def suit_heart(m, s, loc):
    h = heart(s, s * 0.35, m)
    h.location = loc


def suit_diamond(m, s, loc):
    d = extrude_shape([(0, -1.2 * s), (0.8 * s, 0), (0, 1.2 * s), (-0.8 * s, 0)], s * 0.3, m, s * 0.1, 'dia')
    d.location = loc


def suit_spade(m, s, loc):
    h = heart(s, s * 0.35, m)
    h.rotation_euler = (0, math.pi, 0)
    h.location = Vector(loc) + Vector((0, 0, s * 0.15))
    st = extrude_shape([(-0.08 * s, -0.4 * s), (0.08 * s, -0.4 * s), (0.35 * s, -1.0 * s), (-0.35 * s, -1.0 * s)], s * 0.3, m, s * 0.05, 'st')
    st.location = Vector(loc) + Vector((0, 0, -0.15 * s))


def suit_club(m, s, loc):
    loc = Vector(loc)
    for dx, dz in ((0, 0.42), (-0.42, -0.08), (0.42, -0.08)):
        b = sphere(0.36 * s, loc + Vector((dx * s, 0, dz * s)), 32, 16, m)
        b.scale = (1, 0.45, 1)
    st = extrude_shape([(-0.08 * s, -0.1 * s), (0.08 * s, -0.1 * s), (0.32 * s, -0.85 * s), (-0.32 * s, -0.85 * s)], s * 0.3, m, s * 0.05, 'st')
    st.location = loc


RED, BLACK = (0.78, 0.02, 0.06), (0.03, 0.03, 0.04)


@art()
def ace_A(): _card(suit_spade, 'A', BLACK)
@art()
def ace_K(): _card(suit_heart, 'K', RED)
@art()
def ace_Q(): _card(suit_club, 'Q', BLACK)
@art()
def ace_J(): _card(suit_diamond, 'J', RED)
@art()
def ace_S(): _card(suit_spade, None, BLACK)
@art()
def ace_H(): _card(suit_heart, None, RED)
@art()
def ace_C(): _card(suit_club, None, BLACK)
@art()
def ace_D(): _card(suit_diamond, None, RED)


@art()
def ace_W():
    k = M()
    face = pbr('jface', (0.25, 0.05, 0.45), rough=0.3, coat=1.0)
    cube((1.7, 0.1, 2.4), (0, 0.06, 0), face, 0.16)
    b = torus(1.0, 0.04, (0, -0.02, 0), k.gold, rot=(math.pi / 2, 0, 0)); b.scale = (0.8, 1, 1.12)
    # jester crown
    for i, x in enumerate((-0.5, 0, 0.5)):
        c = cone(0.22, 0.0, 0.8, (x, -0.1, 0.35 + (0.15 if i == 1 else 0)), m=k.gold, rot=(0, x * 0.9, 0))
        sphere(0.1, (x * 1.35, -0.1, 0.8 + (0.18 if i == 1 else 0)), 16, 8, k.gem((0.8, 0.02, 0.06)) if i != 1 else k.diamond)
    cube((1.2, 0.12, 0.25), (0, -0.1, 0.0), k.gold, 0.05)
    text('WILD', 0.42, 0.06, 0.015, k.gold, (0, -0.14, -0.6), (math.pi / 2, 0, 0))


# ------------------------------------------------------------------ fish
def fish_body(body_col, belly_col=None, length=2.0, height=0.9, width=0.45, tail_col=None, stripes=None, glow=0.0, metal=0.0, spots=False):
    k = M()
    skin = pbr('skin', body_col, rough=0.25, coat=0.8, sss=0.15, metal=metal, emit=body_col if glow else None, emit_str=glow)
    micro_bump(skin, 120, 0.06, 'voronoi')
    b = sphere(1.0, (0, 0, 0), 64, 32, skin)
    b.scale = (length / 2, width / 2, height / 2)
    if belly_col:
        bl = sphere(1.0, (0.05, -0.02, -height * 0.12), 48, 24, pbr('belly', belly_col, rough=0.3, coat=0.6, sss=0.3))
        bl.scale = (length / 2 * 0.85, width / 2 * 1.02, height / 2 * 0.65)
    tcol = tail_col or tuple(c * 0.75 for c in body_col)
    tc = pbr('tail', tcol, rough=0.3, coat=0.6)
    tail = extrude_shape([(0, 0), (0.7, 0.55), (0.55, 0), (0.7, -0.55)], 0.06, tc, 0.02, 'tail')
    tail.rotation_euler = (0, 0, 0)
    tail.location = (-length / 2 - 0.0, 0, 0)
    tail.scale = (-height * 0.75, 1, height * 0.75)
    top = extrude_shape([(-0.4, 0), (0.3, 0), (-0.1, 0.45)], 0.05, tc, 0.02, 'dorsal')
    top.location = (0, 0, height / 2 * 0.9)
    top.scale = (length * 0.5, 1, height * 0.55)
    for s in (-1, 1):
        e = sphere(0.11 * height, (length / 2 * 0.62, s * width / 2 * 0.75, height * 0.12), 24, 12, pbr('eyew', (1, 1, 1), rough=0.1, coat=1))
        sphere(0.07 * height, (length / 2 * 0.66, s * width / 2 * 0.86, height * 0.12), 16, 8, k.black_lacquer)
        fin = extrude_shape([(0, 0), (-0.35, 0.18), (-0.3, -0.12)], 0.03, tc, 0.01, 'pfin')
        fin.location = (length * 0.12, s * width / 2 * 0.95, -height * 0.1)
        fin.scale = (height, 1, height)
    if stripes:
        sc = pbr('stripe', stripes, rough=0.25, coat=0.8)
        for x in (0.25, -0.1):
            r = torus(1.0, 0.06, (x * length, 0, 0), sc, rot=(0, math.pi / 2, 0))
            r.scale = (height / 2 * 1.01, width / 2 * 1.03, 1)
    if spots:
        rnd = random.Random(4)
        for i in range(14):
            a = rnd.uniform(0, 2 * math.pi)
            x = rnd.uniform(-0.35, 0.35) * length
            sphere(0.05 * height, (x, -width / 2 * 0.9, rnd.uniform(-0.25, 0.3) * height), 12, 6, k.gold)


@art(view=(0, 5))
def fish_clown(): fish_body((1.0, 0.1, 0.0), None, 1.6, 0.9, 0.45, stripes=(0.97, 0.97, 0.95), tail_col=(0.9, 0.05, 0.0))
@art(view=(0, 5))
def fish_angel(): fish_body((0.01, 0.12, 0.85), (1.0, 0.6, 0.0), 1.4, 1.5, 0.3, tail_col=(1.0, 0.55, 0.0))
@art(view=(0, 5))
def fish_lion(): fish_body((0.55, 0.01, 0.02), (0.9, 0.5, 0.3), 1.8, 1.0, 0.5, stripes=(0.98, 0.95, 0.9), tail_col=(0.7, 0.05, 0.05))


@art(view=(0, 5))
def fish_puffer():
    k = M()
    fish_body((0.75, 0.45, 0.02), (0.95, 0.85, 0.6), 1.5, 1.4, 1.3, spots=True)
    rnd = random.Random(2)
    sp = pbr('spike', (0.9, 0.8, 0.5), rough=0.4)
    for i in range(40):
        u, v = rnd.uniform(-1, 1), rnd.uniform(0, 2 * math.pi)
        d = Vector((math.sqrt(1 - u * u) * math.cos(v) * 0.75, math.sqrt(1 - u * u) * math.sin(v) * 0.65, u * 0.7))
        c = cone(0.04, 0.0, 0.2, d * 1.05, m=sp)
        c.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()


@art(view=(-30, 30))
def fish_turtle():
    k = M()
    shell = micro_bump(pbr('shell', (0.18, 0.4, 0.12), rough=0.35, coat=0.8), 8, 0.4, 'voronoi')
    s = sphere(1.0, (0, 0, 0.2), 64, 32, shell); s.scale = (1.2, 1.0, 0.45)
    skin = pbr('tskin', (0.5, 0.65, 0.3), rough=0.5, sss=0.2)
    h = sphere(0.32, (1.3, 0, 0.2), 32, 16, skin); h.scale = (1.3, 0.9, 0.8)
    for s_ in (-1, 1):
        sphere(0.05, (1.55, s_ * 0.18, 0.32), 12, 6, k.black_lacquer)
        for x in (0.6, -0.7):
            f = sphere(0.4, (x, s_ * 1.0, 0.05), 32, 16, skin); f.scale = (0.6, 1.2, 0.18); f.rotation_euler = (0, 0, s_ * (0.5 if x > 0 else -0.4))


@art(view=(-10, 18))
def fish_octopus():
    k = M()
    sk = pbr('oct', (0.75, 0.15, 0.4), rough=0.3, coat=0.7, sss=0.5, sss_radius=(1, 0.3, 0.4))
    h = sphere(0.8, (0, 0, 1.2), 64, 32, sk); h.scale = (1, 0.95, 1.2)
    for s in (-1, 1):
        sphere(0.17, (s * 0.3, -0.62, 1.15), 24, 12, pbr('oe', (1, 1, 1), rough=0.1, coat=1))
        sphere(0.1, (s * 0.3, -0.75, 1.15), 16, 8, k.black_lacquer)
    for i in range(8):
        a = 2 * math.pi * i / 8
        pts = [Vector((0.5 * math.cos(a), 0.5 * math.sin(a), 0.5)), Vector((1.0 * math.cos(a), 1.0 * math.sin(a), 0.1)),
               Vector((1.4 * math.cos(a + 0.4), 1.4 * math.sin(a + 0.4), -0.3)), Vector((1.3 * math.cos(a + 0.9), 1.3 * math.sin(a + 0.9), -0.6))]
        t = curve_tube(pts, 0.16, sk, 32)
        for j, bp in enumerate(t.data.splines[0].bezier_points):
            bp.radius = 1.0 - j * 0.28


@art(view=(0, 62))
def fish_ray():
    k = M()
    sk = pbr('ray', (0.18, 0.3, 0.6), rough=0.3, coat=0.8)
    body = sphere(1.0, (0, 0, 0), 64, 32, sk)
    body.scale = (1.0, 1.6, 0.16)
    for v in body.data.vertices:
        # pointed wing tips
        v.co.y *= 1 + 0.35 * max(0, 1 - abs(v.co.x) * 1.6)
    belly = pbr('rayb', (0.9, 0.93, 0.98), rough=0.4)
    curve_tube([Vector((-0.95, 0, 0)), Vector((-1.8, 0.1, 0.05)), Vector((-2.6, -0.15, 0.0))], 0.05, sk)
    for s_ in (-1, 1):
        sphere(0.08, (0.55, s_ * 0.22, 0.14), 16, 8, k.black_lacquer)
    rnd = random.Random(1)
    for i in range(16):
        sphere(0.05, (rnd.uniform(-0.6, 0.5), rnd.uniform(-1.2, 1.2), 0.15), 12, 6, pbr('rs%d' % i, (0.6, 0.85, 1.0), emit=(0.4, 0.8, 1.0), emit_str=2))


def _shark(col, belly, metal=0.0, glow=None):
    k = M()
    sk = pbr('shark', col, rough=0.25 if not metal else 0.15, metal=metal, coat=0.8)
    micro_bump(sk, 90, 0.04)
    b = sphere(1.0, (0, 0, 0), 64, 32, sk); b.scale = (2.0, 0.55, 0.6)
    bl = sphere(1.0, (0.1, 0, -0.12), 48, 24, pbr('sb', belly, rough=0.3, coat=0.6)); bl.scale = (1.8, 0.52, 0.42)
    tail = extrude_shape([(0, 0), (0.9, 0.9), (0.6, 0), (0.7, -0.5)], 0.08, sk, 0.03, 'st')
    tail.location = (-1.95, 0, 0); tail.scale = (-1, 1, 1)
    d = extrude_shape([(-0.4, 0), (0.4, 0), (-0.2, 0.75)], 0.07, sk, 0.03, 'sd'); d.location = (0.1, 0, 0.5)
    for s in (-1, 1):
        f = extrude_shape([(0, 0), (-0.7, -0.5), (-0.3, -0.1)], 0.05, sk, 0.02, 'pf'); f.location = (0.5, s * 0.45, -0.25)
        f.rotation_euler = (s * 0.5, 0, 0)
        sphere(0.07, (1.55, s * 0.32, 0.15), 16, 8, k.black_lacquer if not glow else pbr('ge', glow, emit=glow, emit_str=6))
    mouth = torus(0.25, 0.025, (1.6, 0, -0.25), pbr('mouth', (0.5, 0.05, 0.08), rough=0.4), rot=(0, math.pi / 2 + 0.4, 0))
    mouth.scale = (1, 1.2, 0.5)


@art(view=(0, 6))
def fish_shark(): _shark((0.35, 0.42, 0.5), (0.9, 0.9, 0.88))
@art(view=(0, 6))
def fish_golden_shark(): _shark((1.0, 0.72, 0.28), (1.0, 0.86, 0.55), metal=1.0, glow=(1, 0.2, 0.1))


@art(view=(0, 6))
def fish_whale():
    k = M()
    sk = pbr('whale', (0.12, 0.25, 0.55), rough=0.3, coat=0.7)
    b = sphere(1.0, (0, 0, 0), 64, 32, sk); b.scale = (2.4, 1.0, 1.0)
    bl = sphere(1.0, (0.3, 0, -0.35), 48, 24, pbr('wb', (0.85, 0.9, 0.95), rough=0.35, coat=0.6)); bl.scale = (2.0, 0.95, 0.65)
    for i in range(6):
        cube((1.6, 0.9, 0.02), (0.6, 0, -0.75 + i * 0.07), pbr('groove', (0.6, 0.65, 0.7), rough=0.5), 0.01).scale = (1, 1.05, 1)
    tail = extrude_shape([(0, 0), (0.5, 1.0), (0.35, 0), (0.5, -1.0)], 0.1, sk, 0.04, 'wt')
    tail.rotation_euler = (math.pi / 2, 0, 0); tail.location = (-2.5, 0, 0.25); tail.scale = (-1, 1, 1)
    for s in (-1, 1):
        sphere(0.09, (1.5, s * 0.72, 0.05), 16, 8, k.black_lacquer)
        f = extrude_shape([(0, 0), (-0.9, -0.7), (-0.4, -0.1)], 0.06, sk, 0.02, 'wf'); f.location = (0.6, s * 0.9, -0.5); f.rotation_euler = (s * 0.7, 0, 0)
    water = pbr('spout', (0.7, 0.9, 1.0), rough=0.05, trans=0.9, ior=1.33)
    for i in range(7):
        a = -0.9 + i * 0.3
        curve_tube([Vector((0.9, 0, 0.95)), Vector((0.9 + math.sin(a) * 0.4, 0, 1.6)), Vector((0.9 + math.sin(a) * 0.9, 0, 1.75))], 0.06, water)


@art(view=(-8, 14))
def fish_dragon():
    k = M()
    sk = pbr('sea_dragon', (0.7, 0.05, 0.08), rough=0.2, coat=1.0, metal=0.3)
    micro_bump(sk, 60, 0.15, 'voronoi')
    pts = [Vector((2.2 * math.cos(t) * (1 - 0.2 * t), 0.6 * math.sin(2 * t), 0.5 * math.sin(t * 1.5))) for t in [i * 0.22 for i in range(16)]]
    body = curve_tube(pts, 0.5, sk, 64)
    for j, bp in enumerate(body.data.splines[0].bezier_points):
        bp.radius = 1.0 - j * 0.055
    head = pts[0]
    h = sphere(0.45, head + Vector((0.25, 0, 0.1)), 48, 24, sk); h.scale = (1.4, 0.8, 0.75)
    for s in (-1, 1):
        cone(0.07, 0.0, 0.7, head + Vector((-0.1, s * 0.2, 0.55)), m=k.gold, rot=(0, -0.7, s * 0.3))
        sphere(0.08, head + Vector((0.55, s * 0.22, 0.25)), 16, 8, pbr('de', (1, 0.8, 0.1), emit=(1, 0.7, 0.1), emit_str=8))
        curve_tube([head + Vector((0.8, s * 0.15, 0)), head + Vector((1.3, s * 0.6, -0.2)), head + Vector((1.5, s * 0.9, -0.6))], 0.025, k.gold)
    for i in range(1, 15):
        p = pts[i]
        cone(0.1, 0.0, 0.35, p + Vector((0, 0, 0.3)), m=k.gold)
    gem(pbr('dorb', (1, 0.85, 0.3), rough=0.05, coat=1, emit=(1, 0.7, 0.2), emit_str=4), 0.32, head + Vector((1.2, 0, 0.6)))


@art(view=(-10, 20))
def cannon():
    k = M()
    base = revolve([(0, 0), (1.1, 0), (1.1, 0.25), (0.9, 0.4), (0, 0.4)], k.gold, 96)
    ring = torus(0.95, 0.06, (0, 0, 0.3), k.gold)
    barrel = revolve([(0, -0.2), (0.42, -0.2), (0.38, 1.6), (0.48, 1.7), (0.48, 1.9), (0.3, 1.9), (0.3, 1.75), (0, 1.75)], pbr('cbar', (0.15, 0.35, 0.75), rough=0.2, metal=0.8, coat=1), 64)
    barrel.location = (0, 0, 0.55)
    for z in (0.8, 1.4):
        torus(0.42, 0.05, (0, 0, 0.55 + z), k.gold)
    sphere(0.55, (0, 0, 0.55), 48, 24, pbr('cdome', (0.15, 0.35, 0.75), rough=0.2, metal=0.8, coat=1))
    gem(k.diamond, 0.18, (0, -0.52, 0.6), (math.pi / 2, 0, 0))


def run(name):
    studio(int(os.environ.get('SIZE', '384')))
    A[name]()
    (yaw, elev), kw = VIEW[name]
    shoot(name, yaw, elev, **kw)


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    for n in (list(A) if not args or args == ['all'] else args):
        try:
            run(n)
        except Exception as e:
            import traceback
            traceback.print_exc()
            print('FAILED', n, e, flush=True)

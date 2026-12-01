"""Treasure chest gift animation: drops in, shakes, the lid bursts open and coins fly out.

    OUT=/tmp/ent/v_chest SAMPLES=16 SIZE=400 FRAMES=1-48 python3 chest_open.py
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from studio import studio, pbr, M, micro_bump
from lib import link, cube, cyl, sphere

OUT = os.environ.get('OUT', '/tmp/ent/v_chest')
S = int(os.environ.get('SIZE', '400'))
F0, F1 = (int(x) for x in os.environ.get('FRAMES', '1-48').split('-'))

sc = studio(S, samples=int(os.environ.get('SAMPLES', '16')))
sc.render.use_motion_blur = True
sc.render.motion_blur_shutter = 0.5
sc.frame_start, sc.frame_end = F0, F1
os.makedirs(OUT, exist_ok=True)
k = M()
wood = micro_bump(pbr('wood', (0.075, 0.025, 0.010), rough=0.45, coat=0.5), 40, 0.25)

chest = link(bpy.data.objects.new('chest', None))
parts = [cube((2.0, 1.25, 0.95), (0, 0, 0.48), wood, 0.05)]
for x in (-0.75, 0, 0.75):
    parts.append(cube((0.12, 1.3, 1.0), (x, 0, 0.48), k.gold, 0.02))
parts.append(cube((2.06, 0.1, 0.12), (0, -0.62, 0.92), k.gold, 0.02))
parts.append(cube((0.24, 0.08, 0.3), (0, -0.66, 0.7), k.gold, 0.03))
rnd = random.Random(7)
for i in range(110):
    x, y = rnd.uniform(-0.9, 0.9), rnd.uniform(-0.5, 0.5)
    z = 0.9 + 0.25 * (1 - (x / 0.95) ** 2) * (1 - (y / 0.6) ** 2) + rnd.uniform(-0.05, 0.05)
    parts.append(cyl(0.12, 0.025, (x, y, z), 24, k.gold, (rnd.uniform(-0.8, 0.8), rnd.uniform(-0.8, 0.8), 0)))
for i in range(10):
    x, y = rnd.uniform(-0.8, 0.8), rnd.uniform(-0.4, 0.4)
    o = sphere(0.09, (x, y, 1.05), 24, 12, rnd.choice([k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75)), k.gem((0.02, 0.55, 0.2)), k.diamond]))
    parts.append(o)
for p in parts:
    p.parent = chest

# lid on a hinge at the back top edge
hinge = link(bpy.data.objects.new('hinge', None))
hinge.parent = chest
hinge.location = (0, 0.62, 0.95)
lid = cyl(0.63, 2.02, (0, -0.62, 0), 64, wood, (0, math.pi / 2, 0))
lid.parent = hinge
for x in (-0.75, 0, 0.75):
    b = cyl(0.645, 0.12, (x, -0.62, 0), 64, k.gold, (0, math.pi / 2, 0))
    b.parent = hinge
# the lower half of the lid sits inside the box when closed; cut it off with a boolean-free trick: scale z
lid.scale = (1, 1, 1)

# light that pours out when it opens
glow = link(bpy.data.objects.new('glow', bpy.data.lights.new('glow', 'POINT')))
glow.parent = chest
glow.location = (0, 0, 1.3)
glow.data.color = (1, 0.8, 0.4)
glow.data.shadow_soft_size = 0.6
beam_m = pbr('beam', (1, 0.85, 0.5), emit=(1, 0.8, 0.4), emit_str=6, alpha=0.35)
beam = link(bpy.data.objects.new('beam', None))  # the light beam is drawn in the app
beam.parent = chest

coins = []
for i in range(22):
    c = cyl(0.13, 0.03, (0, 0, 1.0), 24, k.gold)
    c.parent = chest
    a = rnd.uniform(0, 2 * math.pi)
    coins.append((c, Vector((math.cos(a) * rnd.uniform(0.6, 1.6), math.sin(a) * rnd.uniform(0.3, 0.9) - 0.4, rnd.uniform(2.2, 3.4))), rnd.uniform(0, 3), rnd.uniform(4, 12)))

for loc, col, e in (((4, -4, 5), (1, 0.95, 0.9), 900), ((-5, -2, 2), (0.75, 0.45, 1.0), 600), ((0, 5, 4), (1, 0.8, 0.5), 700)):
    l = link(bpy.data.objects.new('L', bpy.data.lights.new('L', 'AREA')))
    l.data.energy, l.data.color, l.data.size = e, col, 4
    l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()

cam = link(bpy.data.objects.new('cam', bpy.data.cameras.new('cam')))
cam.data.lens = 50
tgt = Vector((0, 0, 1.5))
cam.location = tgt + Vector((-3.2, -6.6, 2.6))
cam.rotation_euler = (tgt - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

OPEN = 26
for f in range(F0 - 1, F1 + 1):
    # drop in with a bounce (frames 1-12)
    t = min(1, max(0, (f - 1) / 11))
    drop = (1 - t) ** 2 * 5 + (abs(math.sin(t * math.pi * 2.2)) * 0.25 * (1 - t) if t > 0.5 else 0)
    shake = math.sin(f * 2.2) * 0.06 * (1 if 14 <= f < OPEN else 0)
    chest.location = (0, 0, drop)
    chest.rotation_euler = (0, shake, 0.35 * (1 - t))
    s = 1 + (0.05 * math.sin((f - 14) * 1.3) if 14 <= f < OPEN else 0)
    chest.scale = (s, s, 1 / s)
    o = min(1, max(0, (f - OPEN) / 5))
    o = 1 - (1 - o) ** 3
    hinge.rotation_euler = (math.radians(-118) * o + (math.radians(-6) * math.sin(f * 2.5) if 18 <= f < OPEN else 0), 0, 0)
    glow.data.energy = 0 if f < OPEN else 350 * min(1, (f - OPEN) / 3)
    beam.scale = (1, 1, 0.01 if f < OPEN else min(1, (f - OPEN) / 6))
    for c, v, ph, spin in coins:
        tt = (f - OPEN) / 24
        if tt <= 0:
            c.hide_render = True
            c.location = (0, 0, 1.0)
        else:
            c.hide_render = False
            c.location = (v.x * tt * 1.6, v.y * tt * 1.6, 1.0 + v.z * tt * 1.6 - 4.5 * tt * tt * 1.6)
            c.rotation_euler = (ph + spin * tt, ph * 0.5 + spin * tt * 0.7, 0)
    for o_ in (chest, hinge, beam, *[c for c, *_ in coins]):
        o_.keyframe_insert('location', frame=f)
        o_.keyframe_insert('rotation_euler', frame=f)
        o_.keyframe_insert('scale', frame=f)
        o_.keyframe_insert('hide_render', frame=f)
    glow.data.keyframe_insert('energy', frame=f)

sc.render.filepath = os.path.join(OUT, 'frame_####')
bpy.ops.render.render(animation=True)

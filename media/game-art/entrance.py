"""Level entrance sample: a supercar drives into the room and stops (transparent frames + shadow).

    OUT=/tmp/ent/frames SAMPLES=24 FRAMES=1-60 python3 entrance.py
Writes frame_####.png (RGBA) and lights.json (screen position of the headlights per frame) for the overlay.
"""
import sys, os, math, json
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view
from studio import studio, pbr
from gifts2 import load_glb
from lib import link

OUT = os.environ.get('OUT', '/tmp/ent/frames')
W, H = int(os.environ.get('W', '540')), int(os.environ.get('H', '960'))
F0, F1 = (int(x) for x in os.environ.get('FRAMES', '1-60').split('-'))
STOP = 40          # frame where the car comes to rest
START_Y = 16.0     # how far back it starts

sc = studio(W, samples=int(os.environ.get('SAMPLES', '24')), env='venice_sunset_1k.hdr', env_strength=0.28, env_rot=2.2)
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.use_motion_blur = True
sc.render.motion_blur_shutter = 0.6
sc.frame_start, sc.frame_end = F0, F1
sc.render.fps = 24
os.makedirs(OUT, exist_ok=True)

load_glb('CarConcept')
PAINTS = {
    'black': dict(color=(0.012, 0.010, 0.016), rough=0.18, metal=0.2),
    'silver': dict(color=(0.55, 0.58, 0.62), rough=0.22, metal=0.9),
    'ruby': dict(color=(0.32, 0.0, 0.03), rough=0.2, metal=0.35),
    'gold': dict(color=(0.95, 0.66, 0.22), rough=0.16, metal=1.0),
}
pk = PAINTS[os.environ.get('PAINT', 'black')]
paint = pbr('vip_paint', pk['color'], rough=pk['rough'], metal=pk['metal'], coat=1.0, coat_rough=0.01)
glass = pbr('glass', (0.01, 0.01, 0.015), rough=0.02, coat=1.0, spec=1.0)
headlamp = pbr('headlamp', (1, 1, 1), emit=(0.85, 0.92, 1.0), emit_str=6)
brake = pbr('brake', (0.6, 0, 0), emit=(1, 0.04, 0.02), emit_str=8)
gold = pbr('gold', (1.0, 0.72, 0.28), rough=0.15, metal=1.0) if os.environ.get('PAINT', 'black') != 'silver' else pbr('chrome', (0.9, 0.9, 0.92), rough=0.08, metal=1.0)
dark = pbr('dark', (0.01, 0.01, 0.012), rough=0.3, coat=1.0)
for o in list(sc.objects):
    if o.type != 'MESH':
        continue
    for slot in o.material_slots:
        m = slot.material
        if not m:
            continue
        if m.name.startswith('Paint'):
            slot.material = paint
        elif m.name.startswith('License'):
            slot.material = dark
        elif m.name.startswith('Rim'):
            slot.material = gold
        elif m.name == 'Glass':
            slot.material = glass
        elif m.name == 'Headlight':
            slot.material = headlamp
        elif m.name == 'Brakelight':
            slot.material = brake

# one rig that moves the whole car
rig = link(bpy.data.objects.new('rig', None))
body = link(bpy.data.objects.new('body', None))  # pitch / bounce
body.parent = rig
for o in list(sc.objects):
    if o.parent is None and o not in (rig, body):
        mw = o.matrix_world.copy()
        o.parent = body
        o.matrix_world = mw

# wheels: spin around the world X axis
spinners = []
bpy.context.view_layer.update()
# the model's front wheels are steered; straighten them like the rear ones
for side in ('L', 'R'):
    fw, rw = sc.objects['WheelFront' + side], sc.objects['WheelRear' + side]
    m = rw.matrix_world.copy()
    m.translation = fw.matrix_world.translation
    fw.matrix_world = m
bpy.context.view_layer.update()
for name in ('WheelFrontL', 'WheelFrontR', 'WheelRearL', 'WheelRearR'):
    w = sc.objects[name]
    pos = w.matrix_world.translation.copy()
    hub = link(bpy.data.objects.new('hub_' + name, None))
    hub.parent = body
    hub.location = pos
    bpy.context.view_layer.update()
    mw = w.matrix_world.copy()
    w.parent = hub
    w.matrix_world = mw
    spinners.append(hub)
R = 0.38

# road shadow
bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, -0.16))
bpy.context.object.is_shadow_catcher = True
bpy.context.object['nobounds'] = True

# headlights (car front is -Y)
heads = []
for x in (-0.72, 0.72):
    l = link(bpy.data.objects.new('head', bpy.data.lights.new('head', 'SPOT')))
    l.data.energy = 900
    l.data.spot_size = math.radians(55)
    l.data.color = (0.85, 0.92, 1.0)
    l.parent = body
    l.location = (x, -2.25, 0.45)
    l.rotation_euler = (math.radians(95), 0, 0)
    heads.append(l)
# purple + gold rim lights for the "VIP" look
for loc, col, e in (((6, 5, 1.2), (0.75, 0.35, 1.0), 1800), ((-5, 4, 3), (1.0, 0.7, 0.3), 2200), ((0, -6, 6), (1, 1, 1), 250)):
    l = link(bpy.data.objects.new('rim', bpy.data.lights.new('rim', 'AREA')))
    l.data.energy, l.data.color, l.data.size = e, col, 4
    l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()

cam = link(bpy.data.objects.new('cam', bpy.data.cameras.new('cam')))
cam.data.lens = float(os.environ.get('LENS', '22'))
bpy.context.view_layer.update()
from lib import scene_bounds
lo, hi, _ = scene_bounds()
CEN = Vector(((lo.x + hi.x) / 2 + float(os.environ.get('AX', '0')), (lo.y + hi.y) / 2 + float(os.environ.get('AY', '0')), lo.z + 0.45))
print('CENTER', lo, hi)
cam.location = CEN + Vector((-3.6, -5.4, 0.75))
cam.rotation_euler = (CEN - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.shift_x = float(os.environ.get('SHIFT', '0.055'))
sc.camera = cam


def ease_out(t):
    return 1 - (1 - t) ** 3


def place(f):
    t = min(1.0, max(0.0, (f - 1) / (STOP - 1)))
    y = START_Y * (1 - ease_out(t))
    # a small swerve while arriving
    x = 1.2 * math.sin(t * math.pi) * (1 - t)
    yaw = -0.18 * math.sin(t * math.pi * 1.2) * (1 - t)
    rig.location = (x, y, 0)
    rig.rotation_euler = (0, 0, yaw)
    # nose dips when braking, then settles with a little bounce
    if f <= STOP:
        pitch = -0.035 * max(0.0, (t - 0.55) / 0.45)
        bounce = 0.0
    else:
        k = f - STOP
        pitch = -0.035 * math.exp(-k / 4) * math.cos(k * 0.9)
        bounce = -0.02 * math.exp(-k / 5) * math.sin(k * 0.9)
    body.rotation_euler = (pitch, 0, 0)
    body.location = (0, 0, bounce)
    for h in spinners:
        h.rotation_euler = (0 if os.environ.get('NOSPIN') else -(START_Y - y) / R, 0, 0)
    # headlights flash twice after stopping
    k = f - STOP
    flash = 1.0 + (4.0 if k in (3, 4, 9, 10) else 0.0)
    for l in heads:
        l.data.energy = 900 * flash


for f in range(F0 - 1, F1 + 1):
    sc.frame_set(f)
    place(f)
    for o in (rig, body, *spinners, *heads):
        o.keyframe_insert('location', frame=f)
        o.keyframe_insert('rotation_euler', frame=f)
    for l in heads:
        l.data.keyframe_insert('energy', frame=f)

info = {}
for f in range(F0, F1 + 1):
    sc.frame_set(f)
    pts = []
    for l in heads:
        p = world_to_camera_view(sc, cam, l.matrix_world.translation)
        pts.append([p.x, 1 - p.y, l.data.energy / 900])
    info[f] = pts
with open(os.path.join(OUT, f'lights_{F0}.json'), 'w') as fh:
    json.dump(info, fh)

sc.render.filepath = os.path.join(OUT, 'frame_####')
bpy.ops.render.render(animation=True)

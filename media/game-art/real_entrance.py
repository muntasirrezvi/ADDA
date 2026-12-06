"""Realistic room entrances from real 3D models (see real_models.sh for the models and their CC-BY credits).

    KIND=car PAINT=silver OUT=/tmp/ent/silver W=540 H=960 SAMPLES=24 FRAMES=1-60 python3 real_entrance.py

KIND: car (PAINT silver|ruby|black|gold), cheetah, panther, heli, yacht, jet, rocket.
Writes frame_####.png (RGBA, transparent background, soft shadow) and, for cars, lights_<F0>.json
(screen position of the two headlights per frame).
Timeline (24 fps, 60 frames): the object arrives by frame 40 (STOP). Cars stop and stay; the helicopter
and the yacht then move on the spot in a 20-frame loop (frames 40..59 repeat seamlessly); the animals,
the jet and the rocket keep going and leave the picture.
"""
import sys, os, math, json
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix, Euler
from bpy_extras.object_utils import world_to_camera_view
from studio import studio, pbr
from lib import link

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.environ.get('REAL_MODELS', os.path.join(HERE, 'models', 'real'))
KIND = os.environ.get('KIND', 'car')
PAINT = os.environ.get('PAINT', 'silver')
OUT = os.environ.get('OUT', f'/tmp/ent/{KIND}')
W, H = int(os.environ.get('W', '540')), int(os.environ.get('H', '960'))
F0, F1 = (int(x) for x in os.environ.get('FRAMES', '1-60').split('-'))
STOP, LOOP = 40, 20
TAU = math.tau

sc = studio(W, samples=int(os.environ.get('SAMPLES', '24')), env='venice_sunset_1k.hdr', env_strength=float(os.environ.get('ENV', '0.5')), env_rot=2.2)
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.use_motion_blur = not os.environ.get('NOBLUR')
sc.render.motion_blur_shutter = 0.5
sc.frame_start, sc.frame_end = F0, F1
sc.render.fps = 24
sc.view_settings.exposure = float(os.environ.get('EXPOSURE', {'jet': '-1.1', 'rocket': '-1.0', 'yacht': '-0.7'}.get(KIND, '-0.55')))
os.makedirs(OUT, exist_ok=True)

# model file, the way it faces after import (unit vector), its length after scaling
SPEC = {
    'car': ('audi_r8/scene.gltf', (1, 0, 0), 4.6),
    'cheetah': ('cheetah/scene.gltf', (0, -1, 0), 4.4),
    'panther': ('cheetah/scene.gltf', (0, -1, 0), 4.4),
    'heli': ('md500/helicopter.gltf', (0, -1, 0), 6.4),
    'yacht': ('yacht/scene.gltf', (0, -1, 0), 9.5),
    'jet': ('fa18/scene.gltf', (-1, 0, 0), 7.5),
    'rocket': ('falcon9/scene.gltf', (0, 0, 1), 13.0),
}
path, fwd, LENGTH = SPEC[KIND]
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, path))
imported = [o for o in bpy.data.objects if o not in before]
bpy.context.view_layer.update()

# one rig moves the whole model; 'body' under it takes pitch/roll/bounce
rig = link(bpy.data.objects.new('rig', None))
body = link(bpy.data.objects.new('body', None))
body.parent = rig
norm = link(bpy.data.objects.new('norm', None))  # turns + scales the raw model into place
norm.parent = body
for o in imported:
    if o.parent is None:
        mw = o.matrix_world.copy()
        o.parent = norm
        o.matrix_world = mw


def bounds(objs):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    mn, mx = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in objs:
        if o.type != 'MESH' or o.hide_render:
            continue
        oe = o.evaluated_get(dg)
        for c in oe.bound_box:
            p = o.matrix_world @ Vector(c)
            mn, mx = Vector(map(min, mn, p)), Vector(map(max, mx, p))
    return mn, mx


# hide what we don't want
for o in imported:
    n = o.name.lower()
    if o.name.startswith('Icosphere'):
        o.hide_render = True
    # the jet flies: wheels up, no carrier catapult bar
    if KIND == 'jet' and o.type == 'MESH' and any(w in n for w in ('gear', 'wheel', 'catapult', 'carrier', 'torus', 'hoder', 'holder')):
        o.hide_render = True
if KIND == 'jet':
    # the model comes with the canopy open: close it (hinge at its back edge)
    hinge = Vector((-1.38, 0, 2.02))
    R = Matrix.Translation(hinge) @ Matrix.Rotation(math.radians(-48), 4, 'Y') @ Matrix.Translation(-hinge)
    for o in imported:
        if o.type == 'MESH' and o.name.startswith('canopy back'):
            o.matrix_world = R @ o.matrix_world

# face the camera (-Y) and scale to LENGTH; the rocket stands up (+Z)
f = Vector(fwd)
if KIND == 'rocket':
    rot = Matrix.Identity(3)
else:
    ang = math.atan2(-1, 0) - math.atan2(f.y, f.x)
    rot = Matrix.Rotation(ang, 3, 'Z')
norm.matrix_world = rot.to_4x4()
mn, mx = bounds(imported)
size = mx - mn
length = size.z if KIND == 'rocket' else size.y
s = LENGTH / length
norm.matrix_world = Matrix.Diagonal((s, s, s, 1)) @ rot.to_4x4()
mn, mx = bounds(imported)
ctr = (mn + mx) / 2
# sit on the floor (z = 0), centred on x/y; flying things are centred in z
off = Vector((-ctr.x, -ctr.y, -mn.z if KIND in ('car', 'cheetah', 'panther', 'yacht') else -ctr.z))
norm.matrix_world = Matrix.Translation(off) @ norm.matrix_world
mn, mx = bounds(imported)
print('SIZE', [round(v, 2) for v in (mx - mn)])

# ------------------------------------------------------------------ materials per kind
def principled(m):
    return next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None) if m and m.use_nodes else None


if KIND == 'car':
    PAINTS = {
        'silver': dict(color=(0.62, 0.64, 0.68), rough=0.16, metal=0.85),
        'ruby': dict(color=(0.30, 0.0, 0.02), rough=0.14, metal=0.4),
        'black': dict(color=(0.010, 0.010, 0.013), rough=0.12, metal=0.3),
        'gold': dict(color=(0.95, 0.66, 0.24), rough=0.13, metal=1.0),
    }
    pk = PAINTS[PAINT]
    paint = pbr('paint_' + PAINT, pk['color'], rough=pk['rough'], metal=pk['metal'], coat=1.0, coat_rough=0.02)
    for o in imported:
        for sl in getattr(o, 'material_slots', []):
            if sl.material and sl.material.name.split('.')[0] in ('Metallic_3', 'R1Mtl'):
                sl.material = paint
    # rims: gold on the gold car, dark chrome otherwise
    rim = pbr('rim', (1.0, 0.75, 0.32) if PAINT == 'gold' else (0.55, 0.56, 0.6), rough=0.2, metal=1.0)
    for o in imported:
        for sl in getattr(o, 'material_slots', []):
            if sl.material and sl.material.name.split('.')[0] == 'Metallic_2':
                sl.material = rim

if KIND == 'panther':
    # a black panther: the cheetah's own fur, darkened, so the spots still shimmer faintly
    for o in imported:
        for sl in getattr(o, 'material_slots', []):
            m = sl.material
            p = principled(m)
            if not p:
                continue
            nt = m.node_tree
            link_in = p.inputs['Base Color'].links
            mul = nt.nodes.new('ShaderNodeMix')
            mul.data_type = 'RGBA'
            mul.blend_type = 'MULTIPLY'
            mul.inputs['Factor'].default_value = 1.0
            a_in = next(i for i in mul.inputs if i.name == 'A' and i.type == 'RGBA')
            b_in = next(i for i in mul.inputs if i.name == 'B' and i.type == 'RGBA')
            out = next(o for o in mul.outputs if o.name == 'Result' and o.type == 'RGBA')
            b_in.default_value = (0.035, 0.032, 0.036, 1)
            if link_in:
                nt.links.new(link_in[0].from_socket, a_in)
            else:
                a_in.default_value = p.inputs['Base Color'].default_value
            nt.links.new(out, p.inputs['Base Color'])
            # glossy black fur: dark body, soft cool highlights
            p.inputs['Roughness'].default_value = 0.42
            p.inputs['Sheen Weight'].default_value = 0.0
            p.inputs['Coat Weight'].default_value = 0.0
            if 'Specular IOR Level' in p.inputs:
                p.inputs['Specular IOR Level'].default_value = 0.22

# ------------------------------------------------------------------ moving parts
spinners = []   # (pivot, axis, radius) — car wheels
rotors = []     # (pivot, axis, turns per LOOP frames)
if KIND == 'car':
    rims = [o for o in imported if o.type == 'MESH' and any(sl.material and sl.material.name.startswith('rim') for sl in o.material_slots)]
    # tyre lettering sits right next to each rim: spin it too
    letters = [o for o in imported if o.type == 'MESH' and any(sl.material and sl.material.name.split('.')[0] == 'material_12' for sl in o.material_slots)]
    for r in rims:
        a, b = bounds([r])
        c = (a + b) / 2
        hub = link(bpy.data.objects.new('hub', None))
        hub.parent = body
        hub.matrix_world = Matrix.Translation(c)
        parts = [r] + [l for l in letters if ((sum(bounds([l]), Vector()) / 2) - c).length < 0.5]
        for p in parts:
            mw = p.matrix_world.copy()
            p.parent = hub
            p.matrix_world = mw
        spinners.append((hub, (b.z - a.z) / 2))
if KIND == 'heli':
    for name, axis, turns in (('Top_rotor', 'Z', 3), ('Tail_Rotor', 'X', 7)):
        o = bpy.data.objects.get(name)
        if not o:
            continue
        a, b = bounds([c for c in o.children_recursive if c.type == 'MESH'])
        piv = link(bpy.data.objects.new('piv_' + name, None))
        piv.parent = body
        piv.matrix_world = Matrix.Translation((a + b) / 2)
        mw = o.matrix_world.copy()
        o.parent = piv
        o.matrix_world = mw
        rotors.append((piv, axis, turns))
    # drop the imported rotor animation: we spin the rotors ourselves so the hover loops seamlessly
    for o in imported:
        if o.animation_data:
            o.animation_data.action = None

# animals run with their own animation
arm = next((o for o in imported if o.type == 'ARMATURE'), None)
if KIND in ('cheetah', 'panther') and arm:
    act = next(iter(bpy.data.actions))
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = None
    tr = ad.nla_tracks.new()
    rl = act.frame_range[1] - act.frame_range[0]
    st = tr.strips.new('run', F0 - 2, act)
    st.scale = float(os.environ.get('STRIDE', '0.75'))
    st.repeat = (F1 - F0 + 6) / (rl * st.scale)

# ------------------------------------------------------------------ engines: afterburner / rocket flame
flames = []


def flame(loc, direction, radius, length, color=(1.0, 0.55, 0.18), strength=30):
    """A glowing exhaust plume: hot white core fading to orange and then to nothing."""
    bpy.ops.mesh.primitive_cone_add(vertices=48, radius1=radius, radius2=radius * 0.15, depth=length, end_fill_type='NOTHING')
    c = bpy.context.object
    m = bpy.data.materials.new('flame')
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    nt.links.new(tc.outputs['Generated'], sep.inputs[0])
    noise = nt.nodes.new('ShaderNodeTexNoise')
    noise.noise_dimensions = '4D'
    noise.inputs['Scale'].default_value = 6
    noise.inputs['Detail'].default_value = 4
    nt.links.new(tc.outputs['Object'], noise.inputs['Vector'])
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[0].color = 0.0, (0, 0, 0, 1)
    ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 1.0, (1, 1, 1, 1)
    # along the plume: Generated Z is 0 at the nozzle (wide end) and 1 at the tip
    inv = nt.nodes.new('ShaderNodeMath')
    inv.operation = 'SUBTRACT'
    inv.inputs[0].default_value = 1.0
    nt.links.new(sep.outputs['Z'], inv.inputs[1])
    mul = nt.nodes.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    nt.links.new(inv.outputs[0], mul.inputs[0])
    nt.links.new(noise.outputs['Fac'], mul.inputs[1])
    mul2 = nt.nodes.new('ShaderNodeMath')
    mul2.operation = 'MULTIPLY'
    mul2.inputs[1].default_value = 2.2
    nt.links.new(mul.outputs[0], mul2.inputs[0])
    nt.links.new(mul2.outputs[0], ramp.inputs['Fac'])
    col = nt.nodes.new('ShaderNodeValToRGB')
    col.color_ramp.elements[0].position, col.color_ramp.elements[0].color = 0.0, (*color, 1)
    col.color_ramp.elements[1].position, col.color_ramp.elements[1].color = 0.75, (1, 0.95, 0.85, 1)
    nt.links.new(inv.outputs[0], col.inputs['Fac'])
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Strength'].default_value = strength
    nt.links.new(col.outputs['Color'], em.inputs['Color'])
    tr = nt.nodes.new('ShaderNodeBsdfTransparent')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(ramp.outputs['Color'], mix.inputs['Fac'])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs['Surface'])
    c.data.materials.append(m)
    # the cone's wide end (-Z) sits on the nozzle, the tip points away along d
    d = Vector(direction).normalized()
    c.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    c.location = Vector(loc) + d * (length / 2)
    bpy.context.view_layer.update()
    mw = c.matrix_world.copy()
    c.parent = body
    bpy.context.view_layer.update()
    c.matrix_world = mw
    c.visible_shadow = False
    l = link(bpy.data.objects.new('glow', bpy.data.lights.new('glow', 'POINT')))
    l.data.color, l.data.energy, l.data.shadow_soft_size = color, strength * 60, radius * 2
    l.parent = body
    l.matrix_world = Matrix.Translation(Vector(loc) + d * radius * 2)
    flames.append((c, noise, l))
    return c


if KIND == 'jet':
    mn, mx = bounds(imported)
    tail = Vector((0, mx.y - 0.05, (mn.z + mx.z) / 2 - 0.05))
    for dx in (-0.22, 0.22):
        flame(tail + Vector((dx, 0, 0)), (0, 1, 0), 0.17, 1.6, color=(1.0, 0.45, 0.15), strength=25)
if KIND == 'rocket':
    mn, mx = bounds(imported)
    flame(Vector((0, 0, mn.z + 0.05)), (0, 0, -1), 0.45, 5.5, color=(1.0, 0.42, 0.08), strength=16)

# ------------------------------------------------------------------ floor: shadow, or water for the yacht
if KIND == 'yacht':
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, float(os.environ.get('WATER', '0.9'))))
    wp = bpy.context.object
    wp['nobounds'] = True
    m = bpy.data.materials.new('sea')
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (0.01, 0.05, 0.08, 1)
    p.inputs['Roughness'].default_value = 0.12
    p.inputs['IOR'].default_value = 1.33
    tc = nt.nodes.new('ShaderNodeTexCoord')
    wave = nt.nodes.new('ShaderNodeTexNoise')
    wave.inputs['Scale'].default_value = 1.6
    wave.inputs['Detail'].default_value = 8
    nt.links.new(tc.outputs['Object'], wave.inputs['Vector'])
    bump = nt.nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.35
    nt.links.new(wave.outputs['Fac'], bump.inputs['Height'])
    nt.links.new(bump.outputs['Normal'], p.inputs['Normal'])
    # soft round edge so the patch of sea fades into the room
    grad = nt.nodes.new('ShaderNodeTexGradient')
    grad.gradient_type = 'SPHERICAL'
    mp = nt.nodes.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (0.17, 0.12, 1)
    nt.links.new(tc.outputs['Object'], mp.inputs['Vector'])
    nt.links.new(mp.outputs['Vector'], grad.inputs['Vector'])
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[1].position = 0.6
    nt.links.new(grad.outputs['Fac'], ramp.inputs['Fac'])
    tr = nt.nodes.new('ShaderNodeBsdfTransparent')
    mix = nt.nodes.new('ShaderNodeMixShader')
    nt.links.new(ramp.outputs['Color'], mix.inputs['Fac'])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(p.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], nt.nodes['Material Output'].inputs['Surface'])
    wp.data.materials.append(m)
    wp.parent = None
    # the water patch travels with the yacht (it is the yacht's own bit of sea)
    sea = wp
elif KIND not in ('rocket', 'jet'):  # things in the sky cast no floor shadow
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
    bpy.context.object.is_shadow_catcher = True
    bpy.context.object['nobounds'] = True
    sea = None
else:
    sea = None

# lights: warm key, cool + purple rims for the "VIP" look
for loc, col, e in (((6, 5, 2.5), (0.75, 0.45, 1.0), 2200), ((-5, 4, 4), (1.0, 0.75, 0.45), 2600), ((-2, -7, 7), (1, 1, 1), 900), ((4, -3, 1.5), (0.7, 0.85, 1.0), 500)):
    l = link(bpy.data.objects.new('rim', bpy.data.lights.new('rim', 'AREA')))
    # the black panther needs softer light or its black fur reads as brown
    l.data.energy, l.data.color, l.data.size = e * float(os.environ.get('LIGHTS', {'panther': '0.3'}.get(KIND, '1'))), col, 5
    l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    if KIND == 'yacht':
        l.visible_glossy = False  # no square light reflections on the sea

heads = []
if KIND == 'car':
    mn, mx = bounds(imported)
    for x in (mn.x + 0.45, mx.x - 0.45):
        l = link(bpy.data.objects.new('head', bpy.data.lights.new('head', 'SPOT')))
        l.data.energy = 900
        l.data.spot_size = math.radians(55)
        l.data.color = (0.85, 0.92, 1.0)
        l.parent = body
        l.location = (x, mn.y + 0.15, 0.68)
        l.rotation_euler = (math.radians(95), 0, 0)
        heads.append(l)

# ------------------------------------------------------------------ camera
cam = link(bpy.data.objects.new('cam', bpy.data.cameras.new('cam')))
cam.data.lens = float(os.environ.get('LENS', '24'))
cam.data.clip_end = 2000
CZ = {'car': 0.6, 'cheetah': 0.8, 'panther': 0.8, 'heli': 2.4, 'yacht': 2.0, 'jet': 1.8, 'rocket': 6.5}[KIND]
DIST = {'car': 1.0, 'cheetah': 1.0, 'panther': 1.0, 'heli': 1.25, 'yacht': 1.6, 'jet': 1.3, 'rocket': 2.6}[KIND] * float(os.environ.get('ZOOM', '1'))
CEN = Vector((0, 0, CZ))
cam.location = CEN + Vector((-3.6, -5.4, 0.9 if KIND != 'rocket' else -1.5)) * DIST
cam.rotation_euler = (CEN - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.shift_x = float(os.environ.get('SHIFT', '0.03'))
sc.camera = cam


def ease_out(t, p=3):
    return 1 - (1 - t) ** p


def lerp(a, b, t):
    return a + (b - a) * t


def place(f):
    """Position of the rig and the body for frame f: (x, y, z, yaw, pitch, roll, bounce)."""
    t = min(1.0, max(0.0, (f - 1) / (STOP - 1)))
    k = f - STOP  # frames after arriving
    L = (f - STOP) % LOOP / LOOP  # 0..1 phase of the hover loop
    if KIND == 'car':
        y = 16.0 * (1 - ease_out(t))
        x = 1.2 * math.sin(t * math.pi) * (1 - t)
        yaw = -0.18 * math.sin(t * math.pi * 1.2) * (1 - t)
        if f <= STOP:
            pitch, bounce = -0.03 * max(0.0, (t - 0.55) / 0.45), 0.0
        else:
            pitch, bounce = -0.03 * math.exp(-k / 4) * math.cos(k * 0.9), -0.02 * math.exp(-k / 5) * math.sin(k * 0.9)
        return x, y, 0, yaw, pitch, 0, bounce, (16.0 - y)
    if KIND in ('cheetah', 'panther'):
        # sprint across the room at a slant (side-on to the camera), centre at frame 40, then out
        # the cheetah runs left to right towards the camera, the panther right to left (both side-on)
        d = Vector((0.78, -0.62, 0)).normalized() if KIND == 'cheetah' else Vector((-0.83, 0.42, 0)).normalized()
        u = (f - STOP) / (STOP - 1)        # -1 at the start, 0 in the middle
        run = float(os.environ.get('RUN_DIST', '11'))  # shorter run = slower, clearer sprint
        dist = run * u if u < 0 else run * u * 1.15
        p = d * dist
        yaw = math.atan2(-d.x, d.y) + math.pi
        return p.x, p.y, 0, yaw, 0, 0, 0, 0
    if KIND == 'heli':
        if f <= STOP:
            e = ease_out(t, 2.4)
            x, y, z = lerp(-6, 0, e), lerp(26, 0, e), lerp(10, 2.2, e)
            pitch = 0.22 * (1 - t) - 0.18 * math.sin(max(0.0, (t - 0.7) / 0.3) * math.pi)  # nose down, then flare
            return x, y, z, 0.35 * (1 - e), pitch, -0.12 * (1 - e), 0, 0
        return 0, 0, 2.2 + 0.12 * math.sin(L * TAU), 0.02 * math.sin(L * TAU), 0.02 * math.cos(L * TAU), 0.015 * math.sin(L * TAU), 0, 0
    if KIND == 'yacht':
        if f <= STOP:
            e = ease_out(t, 2.2)
            x, y = lerp(9, 0, e), lerp(30, 0, e)
            return x, y, 0, lerp(-0.6, 0.5, e), -0.03 * (1 - t), 0.03 * math.sin(t * 5), 0, 0
        return 0, 0, 0.05 * math.sin(L * TAU), 0.5 + 0.01 * math.sin(L * TAU), 0.015 * math.cos(L * TAU), 0.03 * math.sin(L * TAU), 0, 0
    if KIND == 'jet':
        # sweep in from the far right, cross the middle at frame 40 banking, then climb away to the left
        d = Vector((-0.8, -0.6, 0)).normalized()
        u = (f - STOP) / (STOP - 1)
        if u <= 0:
            p = d * (16 * u) + Vector((0, 0, 2.4 - 3 * u * u))
            return p.x, p.y, p.z, math.atan2(-d.x, d.y) + math.pi, 0.05, 0.35 * (1 + u), 0, 0
        v = (f - STOP) / (F1 - STOP)
        p = d * (16 * u) + Vector((0, 0, 2.4 + 14 * v * v))
        return p.x, p.y, p.z, math.atan2(-d.x, d.y) + math.pi, -0.6 * v, 0.35 + 0.9 * v, 0, 0
    if KIND == 'rocket':
        # rises from below the picture, slows through the middle (frame 40), then climbs away fast
        if f <= STOP:
            z = 6.5 - 30 * ((STOP - f) / (STOP - 1)) ** 2.2
        else:
            z = 6.5 + 40 * ((f - STOP) / (F1 - STOP)) ** 2.4
        return 0, 0, z, (f / F1) * 0.5, 0, 0, 0, 0
    return 0, 0, 0, 0, 0, 0, 0, 0


# spinning parts: more motion samples so the blur follows the circle
for piv in [h for h, _ in spinners] + [p for p, _, _ in rotors]:
    for o in [piv, *piv.children_recursive]:
        o.cycles.motion_steps = 6
spin, last_travel = 0.0, None
for f in range(F0 - 1, F1 + 2):
    x, y, z, yaw, pitch, roll, bounce, travelled = place(f)
    # wheel turn per frame, capped: big jumps blur into broken shapes (motion blur blends matrices linearly)
    if last_travel is not None:
        spin += min(0.55, (travelled - last_travel) / 0.36)
    last_travel = travelled
    rig.location = (x, y, z)
    rig.rotation_euler = (0, 0, yaw)
    body.rotation_euler = (pitch, roll, 0)
    body.location = (0, 0, bounce)
    for o in (rig, body):
        o.keyframe_insert('location', frame=f)
        o.keyframe_insert('rotation_euler', frame=f)
    for hub, r in spinners:
        hub.rotation_euler = (-spin, 0, 0)
        hub.keyframe_insert('rotation_euler', frame=f)
    for piv, axis, turns in rotors:
        # rotors: whole turns per loop so the hover repeats; the blur makes them a disc like on video
        a = TAU * turns * f / LOOP
        piv.rotation_euler = (a, 0, 0) if axis == 'X' else (0, 0, a)
        piv.keyframe_insert('rotation_euler', frame=f)
    for c, noise, l in flames:
        # flicker: a phase that repeats every LOOP frames
        ph = TAU * (f % LOOP) / LOOP
        noise.inputs['W'].default_value = math.sin(ph) * 0.6
        noise.inputs['W'].keyframe_insert('default_value', frame=f)
    k = f - STOP
    for l in heads:
        l.data.energy = 900 * (1.0 + (4.0 if k in (3, 4, 9, 10) else 0.0))
        l.data.keyframe_insert('energy', frame=f)
    if sea is not None:
        sea.location = (x, y, sea.location.z)
        sea.keyframe_insert('location', frame=f)
for o in bpy.data.objects:
    ad = o.animation_data
    if ad and ad.action:
        for fc in getattr(ad.action, 'fcurves', []):
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
if heads:
    info = {}
    for f in range(F0, F1 + 1):
        sc.frame_set(f)
        info[f] = [[p.x, 1 - p.y, l.data.energy / 900] for l in heads for p in [world_to_camera_view(sc, cam, l.matrix_world.translation)]]
    with open(os.path.join(OUT, f'lights_{F0}.json'), 'w') as fh:
        json.dump(info, fh)

sc.render.filepath = os.path.join(OUT, 'frame_####')
if os.environ.get('STILLS'):
    for f in [int(x) for x in os.environ['STILLS'].split(',')]:
        sc.frame_set(f)
        sc.render.filepath = os.path.join(OUT, 'frame_%04d' % f)
        bpy.ops.render.render(write_still=True)
else:
    bpy.ops.render.render(animation=True)

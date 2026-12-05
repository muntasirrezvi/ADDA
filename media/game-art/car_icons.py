"""Car Wheel icons: the real Audi R8 model (see real_models.sh) in 8 paints, front three-quarter view.

    OUT=/tmp/caricons SIZE=512 SAMPLES=48 python3 car_icons.py
Writes car_<colour>.png (RGBA, transparent background, soft shadow).
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix
from studio import studio, pbr
from lib import link

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.environ.get('REAL_MODELS', os.path.join(HERE, 'models', 'real'))
OUT = os.environ.get('OUT', '/tmp/caricons')
SIZE = int(os.environ.get('SIZE', '512'))
os.makedirs(OUT, exist_ok=True)

PAINTS = {
    'silver': ((0.62, 0.64, 0.68), 0.85),
    'red': ((0.45, 0.01, 0.02), 0.4),
    'blue': ((0.02, 0.10, 0.55), 0.5),
    'white': ((0.85, 0.86, 0.88), 0.1),
    'green': ((0.03, 0.32, 0.08), 0.5),
    'orange': ((0.95, 0.30, 0.02), 0.4),
    'black': ((0.012, 0.012, 0.015), 0.3),
    'gold': ((0.95, 0.66, 0.24), 1.0),
}

sc = studio(SIZE, samples=int(os.environ.get('SAMPLES', '48')), env='venice_sunset_1k.hdr', env_strength=0.7, env_rot=2.2)
sc.render.resolution_x = sc.render.resolution_y = SIZE
sc.view_settings.exposure = -0.4
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, 'audi_r8/scene.gltf'))
imported = [o for o in bpy.data.objects if o not in before]
bpy.context.view_layer.update()
root = link(bpy.data.objects.new('root', None))
for o in imported:
    if o.parent is None:
        mw = o.matrix_world.copy()
        o.parent = root
        o.matrix_world = mw


def bounds():
    bpy.context.view_layer.update()
    mn, mx = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in imported:
        if o.type != 'MESH':
            continue
        for c in o.bound_box:
            p = o.matrix_world @ Vector(c)
            mn, mx = Vector(map(min, mn, p)), Vector(map(max, mx, p))
    return mn, mx


# front (+X in the model) towards the camera side, 4.6 m long, on the floor
rot = Matrix.Rotation(math.radians(-90), 4, 'Z')
root.matrix_world = rot
mn, mx = bounds()
s = 4.6 / (mx.y - mn.y)
root.matrix_world = Matrix.Diagonal((s, s, s, 1)) @ rot
mn, mx = bounds()
c = (mn + mx) / 2
root.matrix_world = Matrix.Translation((-c.x, -c.y, -mn.z)) @ root.matrix_world

bpy.ops.mesh.primitive_plane_add(size=60)
bpy.context.object.is_shadow_catcher = True
for loc, col, e in (((5, 4, 3), (0.8, 0.6, 1.0), 1600), ((-5, 3, 4), (1.0, 0.8, 0.55), 1800), ((-2, -7, 6), (1, 1, 1), 900)):
    l = link(bpy.data.objects.new('l', bpy.data.lights.new('l', 'AREA')))
    l.data.energy, l.data.color, l.data.size = e, col, 5
    l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()

cam = link(bpy.data.objects.new('cam', bpy.data.cameras.new('cam')))
cam.data.lens = 78
target = Vector((0, 0, 0.55))
cam.location = target + Vector((-4.2, -6.8, 2.6))
cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

slots = [(sl, sl.material.name.split('.')[0]) for o in imported if o.type == 'MESH' for sl in o.material_slots if sl.material]
for name, (color, metal) in PAINTS.items():
    paint = pbr('paint_' + name, color, rough=0.14, metal=metal, coat=1.0, coat_rough=0.02)
    rim = pbr('rim_' + name, (1.0, 0.75, 0.32) if name == 'gold' else (0.55, 0.56, 0.6), rough=0.2, metal=1.0)
    for sl, base in slots:
        if base in ('Metallic_3', 'R1Mtl') or sl.material.name.startswith('paint_'):
            sl.material = paint
        elif base == 'Metallic_2' or sl.material.name.startswith('rim_'):
            sl.material = rim
    sc.render.filepath = os.path.join(OUT, f'car_{name}.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', name)

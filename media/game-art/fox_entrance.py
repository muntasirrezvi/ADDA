"""Spirit Fox entrance: a big glowing fox runs into the room, slows down and looks around.

    OUT=/tmp/ent/v_fox SAMPLES=12 W=360 H=640 FRAMES=1-60 python3 fox_entrance.py
Fox model: Khronos glTF sample "Fox" (CC0 / CC-BY 4.0, by PixelMannen and tomkranis).
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from studio import studio, pbr
from gifts2 import load_glb
from lib import link

OUT = os.environ.get('OUT', '/tmp/ent/v_fox')
W, H = int(os.environ.get('W', '360')), int(os.environ.get('H', '640'))
F0, F1 = (int(x) for x in os.environ.get('FRAMES', '1-60').split('-'))
STOP = 40
START_Y = 14.0

sc = studio(W, samples=int(os.environ.get('SAMPLES', '12')), env='venice_sunset_1k.hdr', env_strength=0.35, env_rot=2.2)
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.use_motion_blur = True
sc.render.motion_blur_shutter = 0.5
sc.frame_start, sc.frame_end = F0, F1
sc.render.fps = 24
os.makedirs(OUT, exist_ok=True)

load_glb('Fox')
arm = sc.objects['root']
fox = sc.objects['fox']
for o in list(sc.objects):
    if o.name.startswith('Icosphere'):
        o.hide_render = True

# magic look: the fox's own texture plus a golden glow on the edges
m = fox.material_slots[0].material
nt = m.node_tree
bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
lw = nt.nodes.new('ShaderNodeLayerWeight')
lw.inputs['Blend'].default_value = 0.35
ramp = nt.nodes.new('ShaderNodeMath')
ramp.operation = 'POWER'
ramp.inputs[1].default_value = 3.0
nt.links.new(lw.outputs['Facing'], ramp.inputs[0])
bsdf.inputs['Emission Color'].default_value = (1.0, 0.72, 0.25, 1)
nt.links.new(ramp.outputs[0], bsdf.inputs['Emission Strength'])
bsdf.inputs['Coat Weight'].default_value = 0.3

rig = link(bpy.data.objects.new('rig', None))
for o in (arm,):
    mw = o.matrix_world.copy()
    o.parent = rig
    o.matrix_world = mw
S = float(os.environ.get('SCALE', '0.038'))
rig.scale = (S, S, S)
bpy.context.view_layer.update()

# run → look around
ad = arm.animation_data or arm.animation_data_create()
ad.action = None
acts = {a.name: a for a in bpy.data.actions}
t1 = ad.nla_tracks.new()
run = acts['Run']
rl = run.frame_range[1] - run.frame_range[0]
s1 = t1.strips.new('run', F0 - 1, run)
s1.repeat = (STOP + 10 - F0) / rl
s1.scale = 0.8  # a bit faster stride
t2 = ad.nla_tracks.new()
s2 = t2.strips.new('survey', STOP - 4, acts['Survey'])
s2.blend_in = 10
s2.extrapolation = 'HOLD'

bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
bpy.context.object.is_shadow_catcher = True

for loc, col, e in (((6, 5, 2.5), (0.75, 0.35, 1.0), 1800), ((-5, 4, 3), (1.0, 0.7, 0.3), 2000), ((0, -6, 6), (1, 1, 1), 300)):
    l = link(bpy.data.objects.new('rim', bpy.data.lights.new('rim', 'AREA')))
    l.data.energy, l.data.color, l.data.size = e, col, 4
    l.location = loc
    l.rotation_euler = (-Vector(loc)).to_track_quat('-Z', 'Y').to_euler()

cam = link(bpy.data.objects.new('cam', bpy.data.cameras.new('cam')))
cam.data.lens = float(os.environ.get('LENS', '24'))
CEN = Vector((0, 0, float(os.environ.get('CZ', '1.1'))))
cam.location = CEN + Vector((-3.4, -5.6, 0.6))
cam.rotation_euler = (CEN - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.shift_x = float(os.environ.get('SHIFT', '0'))
sc.camera = cam


def ease_out(t):
    return 1 - (1 - t) ** 2.4


# the model faces +Y after import in some versions; YAW turns it to run towards the camera (-Y)
YAW = float(os.environ.get('YAW', '0'))
for f in range(F0 - 1, F1 + 1):
    t = min(1.0, max(0.0, (f - 1) / (STOP - 1)))
    y = START_Y * (1 - ease_out(t))
    x = 1.0 * math.sin(t * math.pi) * (1 - t)
    rig.location = (x, y, 0)
    rig.rotation_euler = (0, 0, YAW - 0.15 * math.sin(t * math.pi) * (1 - t))
    rig.keyframe_insert('location', frame=f)
    rig.keyframe_insert('rotation_euler', frame=f)

sc.render.filepath = os.path.join(OUT, 'frame_####')
bpy.ops.render.render(animation=True)

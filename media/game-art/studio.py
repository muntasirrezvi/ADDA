"""Photo-real "luxury studio" look for gift art: HDRI reflections, soft-box lights, rich PBR materials.

The HDRIs are CC0 (Poly Haven, via the three.js examples). They are fetched on first use.
"""
import os, math, urllib.request
import bpy
from mathutils import Vector
from lib import link, scene_bounds, OUT

HERE = os.path.dirname(__file__)
HDRI_DIR = os.path.join(HERE, 'hdri')
HDRI_URL = 'https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/textures/equirectangular/'


def hdri(name='spruit_sunrise_1k.hdr'):
    p = os.path.join(HDRI_DIR, name)
    if not os.path.exists(p):
        os.makedirs(HDRI_DIR, exist_ok=True)
        urllib.request.urlretrieve(HDRI_URL + name, p)
    return p


def studio(size=512, samples=None, env='spruit_sunrise_1k.hdr', env_strength=0.55, env_rot=0.6):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples or int(os.environ.get('SAMPLES', '96'))
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 12
    sc.cycles.glossy_bounces = 8
    sc.cycles.transmission_bounces = 12
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.cycles.sample_clamp_indirect = 8
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    # Standard keeps colours rich and saturated like casino/game art (AgX washes reds into pinks)
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = float(os.environ.get('EXPOSURE', '-0.45'))
    w = bpy.data.worlds.new('w')
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes['Background']
    tex = nt.nodes.new('ShaderNodeTexEnvironment')
    tex.image = bpy.data.images.load(hdri(env))
    mp = nt.nodes.new('ShaderNodeMapping')
    mp.inputs['Rotation'].default_value = (0, 0, env_rot)
    tc = nt.nodes.new('ShaderNodeTexCoord')
    nt.links.new(tc.outputs['Generated'], mp.inputs['Vector'])
    nt.links.new(mp.outputs['Vector'], tex.inputs['Vector'])
    nt.links.new(tex.outputs['Color'], bg.inputs['Color'])
    bg.inputs['Strength'].default_value = env_strength
    return sc


# ------------------------------------------------------------------ materials
def pbr(name, color=(1, 1, 1), rough=0.4, metal=0.0, coat=0.0, coat_rough=0.03, trans=0.0, ior=1.45, sheen=0.0,
        sheen_tint=(1, 1, 1), sss=0.0, sss_radius=(1.0, 0.4, 0.2), emit=None, emit_str=0.0, aniso=0.0, disp=0.0, spec=0.5,
        thin=False, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF']
    p.inputs['Base Color'].default_value = (*color, 1)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    p.inputs['Coat Weight'].default_value = coat
    p.inputs['Coat Roughness'].default_value = coat_rough
    p.inputs['Transmission Weight'].default_value = trans
    p.inputs['IOR'].default_value = ior
    p.inputs['Sheen Weight'].default_value = sheen
    p.inputs['Sheen Tint'].default_value = (*sheen_tint, 1)
    p.inputs['Subsurface Weight'].default_value = sss
    p.inputs['Subsurface Radius'].default_value = sss_radius
    p.inputs['Subsurface Scale'].default_value = 0.05
    p.inputs['Anisotropic'].default_value = aniso
    if 'Specular IOR Level' in p.inputs:
        p.inputs['Specular IOR Level'].default_value = spec
    if disp and 'Dispersion' in p.inputs:
        p.inputs['Dispersion'].default_value = disp
    if emit:
        p.inputs['Emission Color'].default_value = (*emit, 1)
        p.inputs['Emission Strength'].default_value = emit_str
    if alpha < 1:
        p.inputs['Alpha'].default_value = alpha
    return m


def noise_rough(m, lo=0.12, hi=0.3, scale=60.0):
    """Tiny roughness variation: polished metal never looks perfectly uniform."""
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    n = nt.nodes.new('ShaderNodeTexNoise')
    n.inputs['Scale'].default_value = scale
    n.inputs['Detail'].default_value = 8
    r = nt.nodes.new('ShaderNodeMapRange')
    r.inputs['To Min'].default_value = lo
    r.inputs['To Max'].default_value = hi
    nt.links.new(n.outputs['Fac'], r.inputs['Value'])
    nt.links.new(r.outputs['Result'], p.inputs['Roughness'])
    return m


def micro_bump(m, scale=300.0, strength=0.05, kind='noise'):
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexVoronoi' if kind == 'voronoi' else 'ShaderNodeTexNoise')
    t.inputs['Scale'].default_value = scale
    b = nt.nodes.new('ShaderNodeBump')
    b.inputs['Strength'].default_value = strength
    nt.links.new(t.outputs[0 if kind != 'voronoi' else 'Distance'], b.inputs['Height'])
    nt.links.new(b.outputs['Normal'], p.inputs['Normal'])
    return m


def grad(m, c1, c2, axis='Z', lo=0.0, hi=1.0):
    """Two-colour gradient along an object axis (generated coords)."""
    nt = m.node_tree
    p = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    r = nt.nodes.new('ShaderNodeValToRGB')
    r.color_ramp.elements[0].position = lo
    r.color_ramp.elements[0].color = (*c1, 1)
    r.color_ramp.elements[1].position = hi
    r.color_ramp.elements[1].color = (*c2, 1)
    nt.links.new(tc.outputs['Generated'], sep.inputs[0])
    nt.links.new(sep.outputs[axis], r.inputs[0])
    nt.links.new(r.outputs[0], p.inputs['Base Color'])
    return m


class M:
    """A shared palette of realistic materials (built per scene)."""

    def __init__(self):
        self.gold = noise_rough(pbr('gold', (1.0, 0.71, 0.29), rough=0.14, metal=1.0), 0.1, 0.22)
        self.gold_satin = noise_rough(pbr('gold_satin', (1.0, 0.74, 0.36), rough=0.32, metal=1.0, aniso=0.5), 0.26, 0.4)
        self.rose_gold = noise_rough(pbr('rose_gold', (0.98, 0.6, 0.5), rough=0.16, metal=1.0), 0.12, 0.22)
        self.silver = noise_rough(pbr('silver', (0.97, 0.96, 0.94), rough=0.1, metal=1.0), 0.06, 0.16)
        self.chrome = pbr('chrome', (0.95, 0.95, 0.96), rough=0.04, metal=1.0)
        self.diamond = pbr('diamond', (1, 1, 1), rough=0.0, trans=1.0, ior=2.42, disp=0.06)
        self.glass = pbr('glass', (1, 1, 1), rough=0.0, trans=1.0, ior=1.5)
        self.pearl = pbr('pearl', (0.96, 0.93, 0.88), rough=0.18, coat=1.0, sheen=0.6, sheen_tint=(1, 0.85, 0.9), sss=0.3)
        self.black_lacquer = pbr('black_lacquer', (0.012, 0.012, 0.014), rough=0.25, coat=1.0)
        self.white_lacquer = pbr('white_lacquer', (0.86, 0.85, 0.83), rough=0.3, coat=1.0)
        self.red_velvet = pbr('red_velvet', (0.2, 0.0, 0.015), rough=0.92, sheen=0.6, sheen_tint=(1, 0.35, 0.4))
        self.purple_velvet = pbr('purple_velvet', (0.07, 0.0, 0.14), rough=0.92, sheen=0.6, sheen_tint=(0.8, 0.5, 1))
        self.leather = micro_bump(pbr('leather', (0.18, 0.07, 0.03), rough=0.45, coat=0.3), 220, 0.12, 'voronoi')
        self.black_leather = micro_bump(pbr('black_leather', (0.02, 0.018, 0.017), rough=0.42, coat=0.4), 220, 0.12, 'voronoi')

    def gem(self, color, name=None):
        return pbr(name or 'gem', color, rough=0.0, trans=1.0, ior=1.77, disp=0.03)

    def paint(self, color, name='paint', flakes=True):
        m = pbr(name, color, rough=0.35, metal=0.55, coat=1.0, coat_rough=0.02)
        if flakes:
            micro_bump(m, 900, 0.03, 'voronoi')
        return m


# ------------------------------------------------------------------ lights + camera
def softbox(loc, target, energy, size, color=(1, 1, 1), shape='RECTANGLE', sx=None, sy=None):
    l = link(bpy.data.objects.new('L', bpy.data.lights.new('L', 'AREA')))
    l.data.energy = energy
    l.data.color = color
    l.data.shape = shape
    l.data.size = sx or size
    if shape == 'RECTANGLE':
        l.data.size_y = sy or size
    l.location = loc
    l.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return l


def shoot(name, yaw=-18, elev=14, pad=0.98, lens=70, warm=1.0, key=1.0, rim=1.0, size=None):
    """Frame everything, light it like a product shot and render to OUT/gift_<name>.png."""
    sc = bpy.context.scene
    lo, hi, pts = scene_bounds()
    c = (lo + hi) / 2
    rad = max((hi - lo).length / 2, 0.01)
    yaw, elev = math.radians(yaw), math.radians(elev)
    d = Vector((math.sin(yaw) * math.cos(elev), -math.cos(yaw) * math.cos(elev), math.sin(elev)))
    camd = bpy.data.cameras.new('cam')
    cam = link(bpy.data.objects.new('cam', camd))
    sc.camera = cam
    camd.lens = lens
    rot = (-d).to_track_quat('-Z', 'Y')
    inv = rot.to_matrix().inverted()
    fov = 2 * math.atan(18 / camd.lens)
    dist = 1.0
    for p in pts:
        q = inv @ (p - c)
        dist = max(dist, max(abs(q.x), abs(q.y)) * pad / math.tan(fov / 2) + q.z)
    cam.location = c + d * dist
    cam.rotation_euler = rot.to_euler()
    camd.clip_end = dist * 10
    s = rad
    side = d.cross(Vector((0, 0, 1))).normalized()
    # big warm key from upper left, cool fill from the right, two strong rims from behind for edge sparkle
    softbox(c + (d * 3 + side * 3 + Vector((0, 0, 3.5))) * s, c, 260 * key * s * s, 3.2 * s, (1.0, 0.93, 0.82))
    softbox(c + (d * 3 - side * 3.5 + Vector((0, 0, 0.6))) * s, c, 110 * s * s, 4.0 * s, (0.82, 0.88, 1.0))
    softbox(c + (-d * 3 + side * 2.5 + Vector((0, 0, 2.5))) * s, c, 320 * rim * s * s, 1.4 * s, (1.0, 0.9 * warm + 0.1, 0.75 * warm + 0.25))
    softbox(c + (-d * 3 - side * 2.5 + Vector((0, 0, 1.8))) * s, c, 240 * rim * s * s, 1.4 * s, (1, 1, 1))
    # thin strip above for a long specular line on curved metal
    softbox(c + Vector((0, 0, 4.5)) * s, c, 140 * s * s, 1, (1, 1, 1), sx=5 * s, sy=0.5 * s)
    os.makedirs(OUT, exist_ok=True)
    if size:
        sc.render.resolution_x = sc.render.resolution_y = size
    sc.render.filepath = os.path.join(OUT, 'gift_' + name + '.png')
    bpy.ops.render.render(write_still=True)
    print('rendered', name, flush=True)

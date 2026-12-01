"""Animated room theme backgrounds (the still 3D scene; the app animates fireworks, bubbles, stars on top).

    OUT=out SAMPLES=64 python3 themes.py -- castle      # one theme
    OUT=out python3 themes.py                             # all

Portrait 720x1280. The top half stays fairly calm/dark so seat avatars read well; the chat sits on the bottom.
Everything is built from primitives here, so the art is our own (no third-party models).
"""
import math, os, random, sys
import bpy
from mathutils import Vector
from lib import mat, link, OUT

W, H = 720, 1280


def scene(sky_top, sky_mid, sky_bottom, samples=None, lo=0.48, hi=0.72):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples or int(os.environ.get('SAMPLES', '48'))
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.render.resolution_percentage = int(os.environ.get('PCT', '100'))
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGB'
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Punchy'
    w = bpy.data.worlds.new('sky')
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes['Background']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    cr = ramp.color_ramp
    cr.elements[0].position, cr.elements[0].color = 0.0, (*sky_bottom, 1)
    cr.elements[1].position, cr.elements[1].color = 0.55, (*sky_top, 1)
    e = cr.elements.new(0.18)
    e.color = (*sky_mid, 1)
    nt.links.new(tc.outputs['Generated'], sep.inputs[0])
    # Generated Z is 0..1 bottom..top of the sky dome direction
    mr = nt.nodes.new('ShaderNodeMapRange')
    mr.inputs['From Min'].default_value = lo
    mr.inputs['From Max'].default_value = hi
    nt.links.new(sep.outputs['Z'], mr.inputs[0])
    nt.links.new(mr.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 1.0
    return sc


def camera(loc, target, lens=28, shift_y=0.0):
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    link(cam)
    cam.location = loc
    d = Vector(target) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.shift_y = shift_y
    cam.data.sensor_fit = 'VERTICAL'
    bpy.context.scene.camera = cam
    return cam


def emit(name, color, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    em.inputs['Color'].default_value = (*color, 1)
    em.inputs['Strength'].default_value = strength
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def windows_mat(name, wall, lit, scale=6.0, seed=0.0):
    """Building facade: a brick grid where some bricks glow like lit windows."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (*wall, 1)
    bsdf.inputs['Roughness'].default_value = 0.6
    tc = nt.nodes.new('ShaderNodeTexCoord')
    br = nt.nodes.new('ShaderNodeTexBrick')
    br.inputs['Scale'].default_value = scale
    br.inputs['Mortar Size'].default_value = 0.08
    br.inputs['Color1'].default_value = (1, 1, 1, 1)
    br.inputs['Color2'].default_value = (0, 0, 0, 1)
    br.inputs['Mortar'].default_value = (0, 0, 0, 1)
    br.offset = 0.0
    nz = nt.nodes.new('ShaderNodeTexWhiteNoise')
    nz.noise_dimensions = '3D'
    mul = nt.nodes.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    gt = nt.nodes.new('ShaderNodeMath')
    gt.operation = 'GREATER_THAN'
    gt.inputs[1].default_value = 0.78
    flo = nt.nodes.new('ShaderNodeVectorMath')
    flo.operation = 'SNAP'
    flo.inputs[1].default_value = (1 / scale, 1 / scale, 1 / scale)
    nt.links.new(tc.outputs['Object'], br.inputs['Vector'])
    nt.links.new(tc.outputs['Object'], flo.inputs[0])
    nt.links.new(flo.outputs[0], nz.inputs['Vector'])
    nt.links.new(nz.outputs['Value'], gt.inputs[0])
    nt.links.new(br.outputs['Fac'], mul.inputs[0])
    nt.links.new(gt.outputs[0], mul.inputs[1])
    nt.links.new(mul.outputs[0], bsdf.inputs['Emission Strength'])
    bsdf.inputs['Emission Color'].default_value = (*lit, 1)
    em = nt.nodes.new('ShaderNodeMath')
    em.operation = 'MULTIPLY'
    em.inputs[1].default_value = 4.0
    nt.links.new(mul.outputs[0], em.inputs[0])
    nt.links.new(em.outputs[0], bsdf.inputs['Emission Strength'])
    return m


def prim(kind, m=None, **kw):
    getattr(bpy.ops.mesh, 'primitive_' + kind + '_add')(**kw)
    o = bpy.context.active_object
    if m:
        o.data.materials.append(m)
    return o


def shade_smooth(o):
    for p in o.data.polygons:
        p.use_smooth = True


def sun(rot, energy, color=(1, 1, 1), angle=0.05):
    l = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
    l.data.energy = energy
    l.data.color = color
    l.data.angle = angle
    l.rotation_euler = rot
    link(l)
    return l


def point(loc, energy, color, radius=0.3):
    l = bpy.data.objects.new('pt', bpy.data.lights.new('pt', 'POINT'))
    l.data.energy = energy
    l.data.color = color
    l.data.shadow_soft_size = radius
    l.location = loc
    link(l)
    return l


def stars(n, radius, zmin, seed=3, size=(0.03, 0.09)):
    random.seed(seed)
    m = emit('star', (1, 0.96, 0.85), 18)
    for _ in range(n):
        a = random.uniform(-2.2, 0.9)  # spread in front of the camera (camera looks +Y)
        el = random.uniform(zmin, 1.25)
        r = radius
        loc = (r * math.sin(a) * math.cos(el), r * math.cos(a) * math.cos(el), r * math.sin(el))
        prim('ico_sphere', m, subdivisions=1, radius=random.uniform(*size), location=loc)


# ===================================================================== castle
def tower(x, y, r, h, wall, roof, win, roof_h=None, win_rows=3):
    t = prim('cylinder', wall, vertices=40, radius=r, depth=h, location=(x, y, h / 2))
    shade_smooth(t)
    rh = roof_h or r * 2.6
    c = prim('cone', roof, vertices=40, radius1=r * 1.18, radius2=0, depth=rh, location=(x, y, h + rh / 2))
    shade_smooth(c)
    prim('torus', roof, major_radius=r * 1.05, minor_radius=r * 0.08, location=(x, y, h))
    # flag pole + glowing tip
    prim('cylinder', roof, vertices=8, radius=0.02, depth=0.6, location=(x, y, h + rh + 0.25))
    # windows facing the camera (camera is at -Y)
    for row in range(win_rows):
        z = h * (0.35 + row * 0.2)
        for k in (-0.35, 0.35) if r > 0.45 else (0,):
            a = k
            wx, wy = x + math.sin(a) * r * 0.98, y - math.cos(a) * r * 0.98
            prim('cube', win, size=1, location=(wx, wy, z), scale=(r * 0.18, 0.05, r * 0.32), rotation=(0, 0, a))
    return t


def castle():
    scene(sky_top=(0.004, 0.004, 0.025), sky_mid=(0.05, 0.02, 0.15), sky_bottom=(0.34, 0.09, 0.3), lo=0.49, hi=0.7)
    wall = mat('wall', (0.2, 0.19, 0.36), rough=0.75)
    roof = mat('roof', (1.0, 0.72, 0.22), rough=0.3, metal=1.0, emit=(1.0, 0.6, 0.15), emit_str=0.25)
    win = emit('win', (1.0, 0.72, 0.3), 14)
    # main keep and towers (castle sits behind the hill, around y = 14)
    y0 = 14
    tower(0, y0, 1.1, 7.5, wall, roof, win, win_rows=4)
    tower(-2.6, y0 + 0.8, 0.75, 5.4, wall, roof, win)
    tower(2.6, y0 + 0.8, 0.75, 5.4, wall, roof, win)
    tower(-4.6, y0 + 1.8, 0.55, 3.8, wall, roof, win, win_rows=2)
    tower(4.6, y0 + 1.8, 0.55, 3.8, wall, roof, win, win_rows=2)
    tower(-1.3, y0 + 2.5, 0.5, 6.4, wall, roof, win, win_rows=3)
    tower(1.4, y0 + 2.6, 0.45, 6.9, wall, roof, win, win_rows=3)
    # curtain walls with battlements
    for sx in (-1, 1):
        prim('cube', wall, size=1, location=(sx * 1.85, y0 + 0.6, 1.6), scale=(1.6, 0.6, 3.2))
        prim('cube', wall, size=1, location=(sx * 3.6, y0 + 1.3, 1.2), scale=(1.9, 0.5, 2.4))
        for i in range(5):
            prim('cube', wall, size=1, location=(sx * (1.2 + i * 0.32), y0 + 0.28, 3.35), scale=(0.16, 0.12, 0.3))
    # gate glow
    prim('cube', win, size=1, location=(0, y0 - 1.05, 0.9), scale=(0.7, 0.05, 1.4))
    # hill + path
    hill = prim('uv_sphere', mat('hill', (0.07, 0.05, 0.14), rough=0.9), segments=64, ring_count=32, radius=14, location=(0, y0 - 1, -12.6))
    shade_smooth(hill)
    far = prim('uv_sphere', mat('far', (0.16, 0.07, 0.26), rough=0.9), segments=48, ring_count=24, radius=30, location=(0, y0 + 26, -26.5))
    shade_smooth(far)
    # moon
    prim('uv_sphere', emit('moon', (1.0, 0.93, 0.78), 6), radius=2.2, location=(-7.5, y0 + 30, 18))
    stars(220, 60, 0.18)
    # tiny lit houses on the hill
    random.seed(9)
    for i in range(26):
        x = random.uniform(-7, 7)
        y = y0 - 4 + random.uniform(-2, 3)
        z = math.sqrt(max(0, 14 ** 2 - x ** 2 - (y - (y0 - 1)) ** 2)) - 12.6
        if z < -2.5:
            continue
        prim('cube', mat('house', (0.2, 0.14, 0.28), rough=0.8), size=1, location=(x, y, z + 0.18), scale=(0.35, 0.3, 0.36))
        prim('cube', win, size=1, location=(x, y - 0.16, z + 0.2), scale=(0.08, 0.02, 0.1))
    sun((math.radians(60), 0, math.radians(-30)), 0.6, (0.6, 0.6, 1.0))
    point((0, y0 - 3, 2), 250, (1, 0.55, 0.3), 1.5)
    sun((math.radians(55), 0, math.radians(20)), 1.2, (1.0, 0.75, 0.45))
    point((-9, y0 - 6, 12), 3000, (0.55, 0.6, 1.0), 4)
    camera((0, -12, 0.6), (0, y0, 6.5), lens=27)
    return 'castle'


# ===================================================================== ocean palace
def ocean():
    scene(sky_top=(0.02, 0.32, 0.45), sky_mid=(0.0, 0.12, 0.25), sky_bottom=(0.0, 0.03, 0.08))
    sc = bpy.context.scene
    # water haze: a big volume box
    vol = prim('cube', None, size=1, location=(0, 10, 6), scale=(60, 60, 30))
    vm = bpy.data.materials.new('haze')
    vm.use_nodes = True
    nt = vm.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    v = nt.nodes.new('ShaderNodeVolumePrincipled')
    v.inputs['Color'].default_value = (0.2, 0.6, 0.75, 1)
    v.inputs['Density'].default_value = 0.03
    v.inputs['Anisotropy'].default_value = 0.6
    nt.links.new(v.outputs[0], out.inputs['Volume'])
    vol.data.materials.append(vm)
    sc.cycles.volume_step_rate = 4
    # sandy floor with ripples
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 10, 0))
    fl = bpy.context.active_object
    sub = fl.modifiers.new('s', 'SUBSURF')
    sub.subdivision_type = 'SIMPLE'
    sub.levels = sub.render_levels = 6
    tex = bpy.data.textures.new('dunes', 'CLOUDS')
    tex.noise_scale = 3.0
    dsp = fl.modifiers.new('d', 'DISPLACE')
    dsp.texture = tex
    dsp.strength = 0.7
    fl.data.materials.append(mat('sand', (0.14, 0.2, 0.22), rough=0.9))
    shade_smooth(fl)
    # sunken palace: columns, arch dome
    marble = mat('marble', (0.78, 0.82, 0.88), rough=0.35)
    gold = mat('gold', (1.0, 0.7, 0.2), rough=0.2, metal=1.0)
    y0 = 16
    for i, x in enumerate((-4.5, -2.7, -0.9, 0.9, 2.7, 4.5)):
        c = prim('cylinder', marble, vertices=32, radius=0.32, depth=6 if i not in (0, 5) else 4.6, location=(x, y0, 3 if i not in (0, 5) else 2.3))
        shade_smooth(c)
        prim('cube', gold, size=1, location=(x, y0, 0.15), scale=(0.9, 0.9, 0.3))
    prim('cube', marble, size=1, location=(0, y0, 6.2), scale=(8.0, 1.2, 0.5))
    d = prim('uv_sphere', gold, segments=64, ring_count=32, radius=2.6, location=(0, y0 + 0.3, 6.4))
    d.scale = (1, 1, 0.8)
    shade_smooth(d)
    prim('cone', gold, vertices=24, radius1=0.25, radius2=0, depth=1.4, location=(0, y0 + 0.3, 9.1))
    glow = emit('glow', (0.4, 1.0, 0.95), 20)
    prim('uv_sphere', glow, radius=0.5, location=(0, y0 - 0.2, 3.2))
    point((0, y0 - 0.6, 3.2), 1500, (0.4, 1.0, 0.9), 0.5)
    # corals and rocks
    random.seed(4)
    cols = [(1.0, 0.35, 0.45), (1.0, 0.55, 0.2), (0.75, 0.3, 0.95), (0.25, 0.9, 0.7), (1.0, 0.85, 0.3)]
    for i in range(46):
        x = random.uniform(-9, 9)
        y = random.uniform(2, 13)
        if abs(x) < 1.4 and y < 8:
            continue  # keep a sandy path in the middle
        col = cols[i % len(cols)]
        cm = mat('coral%d' % i, col, rough=0.6, sss=0.2)
        kind = i % 3
        if kind == 0:
            for k in range(random.randint(3, 6)):
                h = random.uniform(0.6, 1.6)
                o = prim('cylinder', cm, vertices=10, radius=random.uniform(0.06, 0.12), depth=h,
                         location=(x + random.uniform(-0.3, 0.3), y + random.uniform(-0.3, 0.3), h / 2),
                         rotation=(random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), 0))
                prim('uv_sphere', cm, radius=0.14, location=(o.location.x + math.sin(o.rotation_euler.y) * h / 2, o.location.y - math.sin(o.rotation_euler.x) * h / 2, h * 0.95))
        elif kind == 1:
            b = prim('ico_sphere', cm, subdivisions=3, radius=random.uniform(0.4, 0.8), location=(x, y, 0.3))
            b.scale = (1, 1, 0.7)
            shade_smooth(b)
        else:
            r = prim('ico_sphere', mat('rock%d' % i, (0.25, 0.28, 0.32), rough=0.9), subdivisions=2, radius=random.uniform(0.5, 1.2), location=(x, y, 0.1))
            r.scale = (1.3, 1, 0.6)
    # sea weed strands
    weed = mat('weed', (0.1, 0.55, 0.3), rough=0.6)
    for i in range(30):
        x = random.choice([-1, 1]) * random.uniform(2, 9)
        y = random.uniform(3, 14)
        h = random.uniform(1.5, 3.5)
        o = prim('cylinder', weed, vertices=6, radius=0.05, depth=h, location=(x, y, h / 2), rotation=(random.uniform(-0.2, 0.2), random.uniform(-0.3, 0.3), 0))
    # light from the surface
    sun((math.radians(15), math.radians(-10), 0), 4.5, (0.7, 0.95, 1.0), angle=0.15)
    camera((0, -4, 2.0), (0, y0, 4.8), lens=24)
    return 'ocean'


# ===================================================================== sky lounge
def lounge():
    scene(sky_top=(0.004, 0.004, 0.03), sky_mid=(0.05, 0.02, 0.16), sky_bottom=(0.32, 0.1, 0.3), lo=0.49, hi=0.66)
    marble = mat('floor', (0.05, 0.04, 0.07), rough=0.12, coat=1.0)
    gold = mat('gold', (1.0, 0.72, 0.25), rough=0.18, metal=1.0)
    stone = mat('stone', (0.9, 0.86, 0.8), rough=0.35)
    # balcony floor
    prim('cube', marble, size=1, location=(0, 3, -0.1), scale=(10, 8, 0.2))
    # columns framing the view on both sides of the screen
    for x in (-2.15, 2.15):
        c = prim('cylinder', stone, vertices=48, radius=0.32, depth=9, location=(x, 5.5, 4.5))
        shade_smooth(c)
        prim('cube', gold, size=1, location=(x, 5.5, 0.2), scale=(0.9, 0.9, 0.4))
        for z in (0.55, 8.6):
            t = prim('torus', gold, major_radius=0.36, minor_radius=0.07, location=(x, 5.5, z))
    # golden railing
    prim('cube', gold, size=1, location=(0, 7.4, 1.05), scale=(10, 0.12, 0.1))
    prim('cube', gold, size=1, location=(0, 7.4, 0.12), scale=(10, 0.14, 0.12))
    for i in range(25):
        x = -4.8 + i * 0.4
        b = prim('cylinder', gold, vertices=12, radius=0.035, depth=0.95, location=(x, 7.4, 0.58))
        shade_smooth(b)
    # city far below: towers with lit windows
    random.seed(11)
    lits = [(1, 0.75, 0.4), (1, 0.55, 0.75), (0.55, 0.8, 1.0)]
    dark = mat('bld', (0.02, 0.018, 0.04), rough=0.5)
    wins = [emit('w%d' % k, lits[k], 6) for k in range(3)]
    for i in range(70):
        x = random.uniform(-40, 40)
        y = random.uniform(45, 110)
        h = random.uniform(6, 30) * (1.4 if abs(x) < 12 else 1.0)
        w = random.uniform(2.5, 5)
        prim('cube', dark, size=1, location=(x, y, -38 + h / 2), scale=(w, w, h))
        lit = wins[i % 3]
        for k in range(int(h * 0.9)):
            if random.random() < 0.55:
                continue
            prim('cube', lit, size=1, location=(x + random.uniform(-w * 0.38, w * 0.38), y - w / 2 - 0.02, -38 + random.uniform(0.8, h - 0.6)),
                 scale=(w * 0.12, 0.02, 0.35))
        if i % 4 == 0:
            prim('ico_sphere', emit('beacon%d' % i, (1, 0.25, 0.25), 40), subdivisions=1, radius=0.25, location=(x, y, -38 + h + 0.3))
    # street-light haze dots
    for i in range(300):
        prim('ico_sphere', emit('st%d' % (i % 3), lits[i % 3], 30), subdivisions=1, radius=random.uniform(0.06, 0.15),
             location=(random.uniform(-50, 50), random.uniform(25, 90), -37.5))
    # moon with a soft halo
    prim('uv_sphere', emit('moon', (1.0, 0.92, 0.78), 6), segments=64, ring_count=32, radius=7, location=(-12, 160, 46))
    stars(260, 160, 0.16, seed=5, size=(0.08, 0.22))
    # warm lanterns
    lamp = emit('lamp', (1.0, 0.72, 0.38), 18)
    for x in (-1.2, 1.2):
        prim('cylinder', gold, vertices=8, radius=0.015, depth=1.5, location=(x, 5.2, 7.6))
        l = prim('uv_sphere', lamp, radius=0.22, location=(x, 5.2, 6.75))
        point((x, 4.9, 6.7), 80, (1, 0.7, 0.4), 0.3)
    sun((math.radians(70), 0, math.radians(160)), 0.5, (0.7, 0.7, 1.0))
    point((0, 2, 3), 150, (1, 0.6, 0.85), 2)
    camera((0, -4.5, 2.6), (0, 30, 4.6), lens=24)
    return 'lounge'


THEMES = {'castle': castle, 'ocean': ocean, 'lounge': lounge}

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else list(THEMES)
    os.makedirs(OUT, exist_ok=True)
    for name in args:
        THEMES[name]()
        sc = bpy.context.scene
        sc.render.filepath = os.path.join(OUT, 'theme_%s.png' % name)
        bpy.ops.render.render(write_still=True)
        print('wrote', sc.render.filepath)

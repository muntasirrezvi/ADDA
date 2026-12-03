"""Home screen art (banners and ranking badges), same studio look as the gifts.

    OUT=out SIZE=512 python3 home_art.py chest_coins ruby_star shield
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from lib import cyl, cube, sphere, bev, revolve
from studio import studio, pbr, M, shoot, micro_bump
import gifts2
from gifts2 import gem
from assets import star_mesh

G = {}


def art(view=(-18, 14), **kw):
    def deco(fn):
        G[fn.__name__] = (fn, view, kw)
        return fn
    return deco


def coin(k, loc, rot, r=0.2):
    c = cyl(r, 0.04, loc, 48, k.gold, rot)
    bev(c, 0.012, 3)
    # raised centre with a star so it reads as a coin
    cyl(r * 0.62, 0.05, loc, 40, k.gold_satin, rot)
    st = star_mesh(k.gold, 0.035)
    st.scale = (r * 0.4, r * 0.4, 1)
    st.location = loc
    st.rotation_euler = rot
    return c


@art(view=(-26, 18), pad=0.96)
def chest_coins():
    """Open treasure chest with gold coins flying up out of it (Invite friends)."""
    k = M()
    wood = micro_bump(pbr('wood', (0.09, 0.025, 0.01), rough=0.38, coat=0.8), 40, 0.25)
    cube((2.0, 1.25, 0.95), (0, 0, 0.48), wood, 0.05)
    # half-round lid, hinged at the back and swung open
    lid = cyl(0.625, 2.0, (0, 0, 0), 64, wood, (0, math.pi / 2, 0))
    import bmesh
    bpy.context.view_layer.objects.active = lid
    bm = bmesh.new()
    bm.from_mesh(lid.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_outer=True)
    bmesh.ops.contextual_create(bm, geom=[e for e in bm.edges if e.is_boundary])
    bm.to_mesh(lid.data)
    bm.free()
    # local x is world z after the rotation: the half kept is the dome; hinge it at the back edge
    lid.location = (0, 0.625, 0.95)
    lid.rotation_euler = (math.radians(-105), math.pi / 2, 0)
    for x in (-0.75, 0.75):
        cube((0.14, 1.3, 1.0), (x, 0, 0.48), k.gold, 0.02)
    cube((2.06, 1.31, 0.1), (0, 0, 0.05), k.gold, 0.02)
    cube((2.06, 0.1, 0.12), (0, -0.62, 0.9), k.gold, 0.02)
    cube((0.26, 0.08, 0.34), (0, -0.66, 0.66), k.gold, 0.03)
    rnd0 = random.Random(7)
    for i in range(150):
        x, y = rnd0.uniform(-0.92, 0.92), rnd0.uniform(-0.55, 0.5)
        z = 0.95 + 0.4 * (1 - (x / 0.95) ** 2) * (1 - (y / 0.6) ** 2) + rnd0.uniform(-0.05, 0.05)
        cyl(0.13, 0.03, (x, y, z), 32, k.gold, (rnd0.uniform(-0.8, 0.8), rnd0.uniform(-0.8, 0.8), 0))
    for i in range(10):
        x, y = rnd0.uniform(-0.8, 0.8), rnd0.uniform(-0.45, 0.3)
        z = 1.1 + 0.3 * (1 - (x / 0.95) ** 2) * (1 - (y / 0.6) ** 2)
        gem(rnd0.choice([k.gem((0.75, 0.02, 0.06)), k.gem((0.05, 0.12, 0.75)), k.gem((0.02, 0.55, 0.2)), k.diamond]), rnd0.uniform(0.08, 0.13), (x, y, z), (rnd0.random(), rnd0.random(), 0))
    k = M()
    rnd = random.Random(11)
    for i in range(9):
        t = i / 10
        x = -0.2 + 1.3 * t + rnd.uniform(-0.15, 0.15)
        z = 1.6 + 1.0 * t + rnd.uniform(-0.2, 0.2)
        coin(k, (x, rnd.uniform(-0.4, 0.2), z), (rnd.uniform(0.3, 1.3), rnd.uniform(-0.6, 0.6), rnd.uniform(0, 3)), 0.16 + 0.06 * rnd.random())


@art(view=(-20, 20), pad=0.95)
def coin_stacks():
    """Stacks of gold coins with a few tumbling on top (Top up)."""
    k = M()
    rnd = random.Random(5)
    for (x, y, n) in ((-0.45, 0.1, 7), (0.0, -0.15, 10), (0.45, 0.15, 5), (0.32, -0.45, 3)):
        for j in range(n):
            coin(k, (x + rnd.uniform(-0.015, 0.015), y + rnd.uniform(-0.015, 0.015), 0.045 * j + 0.02), (0, 0, rnd.uniform(0, 3)), 0.22)
    for i in range(4):
        coin(k, (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.3, 0.2), 0.6 + 0.18 * i), (rnd.uniform(0.6, 1.3), rnd.uniform(-0.5, 0.5), rnd.uniform(0, 3)), 0.2)


@art(view=(-16, 10), pad=0.95)
def ruby_star():
    """Pink crystal star badge (Top stars)."""
    k = M()
    ruby = pbr('ruby', (0.85, 0.02, 0.22), rough=0.04, trans=0.55, ior=1.77, coat=1.0)
    s = star_mesh(ruby, 0.38)
    s.rotation_euler = (math.radians(90), 0, 0)
    bev(s, 0.025, 2)
    # thin gold outline behind it
    b = star_mesh(k.gold, 0.2)
    b.scale = (1.12, 1.12, 1.0)
    b.rotation_euler = (math.radians(90), 0, 0)
    b.location = (0, 0.12, 0)
    bev(b, 0.03, 3)
    gem(k.diamond, 0.16, (0, -0.42, 0), (math.radians(90), 0, 0))


@art(view=(-14, 10), pad=0.98)
def shield():
    """Gold shield with a blue enamel face (Family)."""
    k = M()
    enamel = micro_bump(pbr('enamel', (0.015, 0.04, 0.3), rough=0.15, coat=1.0), 200, 0.04)
    pts = []
    n = 48
    for i in range(n + 1):
        t = i / n
        a = math.pi * t
        # rounded top, pointed bottom
        x = math.sin(a) * (1.0 if t < 0.5 else 1.0 - 0.15 * (t - 0.5))
        z = 1.0 - 2.4 * t ** 1.6
        pts.append((x, z))
    import bmesh
    for scale, mat, depth, y in ((1.0, k.gold, 0.22, 0.0), (0.82, enamel, 0.26, -0.03)):
        me = bpy.data.meshes.new('sh')
        bm = bmesh.new()
        ring = [bm.verts.new((px * scale, 0, pz * scale + (1 - scale) * 0.4)) for px, pz in pts]
        ring += [bm.verts.new((-px * scale, 0, pz * scale + (1 - scale) * 0.4)) for px, pz in reversed(pts[1:-1])]
        f = bm.faces.new(ring)
        r = bmesh.ops.extrude_face_region(bm, geom=[f])
        for v in r['geom']:
            if isinstance(v, bmesh.types.BMVert):
                v.co.y -= depth
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new('sh', me)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(mat)
        o.location.y = y
        bev(o, 0.04, 3)
    s = star_mesh(k.gold, 0.12)
    s.rotation_euler = (math.radians(90), 0, 0)
    s.scale = (0.42, 0.42, 1)
    s.location = (0, -0.34, 0.15)
    bev(s, 0.02, 2)


def run(name):
    fn, (yaw, elev), kw = G[name]
    studio(int(os.environ.get('SIZE', '512')))
    fn()
    shoot(name, yaw, elev, **kw)


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    for n in (args or list(G)):
        run(n)

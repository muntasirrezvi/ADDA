"""Room Rocket art: one upright rocket per rocket level (colours change with the level).

    OUT=out SIZE=384 python3 room_rockets.py
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from lib import revolve, sphere, cone, torus, cube, bev
from studio import studio, pbr, M, shoot

# level -> (body, trim, window)
LOOKS = {
    1: ((0.92, 0.93, 0.96), (0.1, 0.45, 0.95), (0.3, 0.75, 1.0)),
    2: ((0.92, 0.9, 0.96), (0.45, 0.12, 0.85), (0.75, 0.45, 1.0)),
    3: ((0.95, 0.93, 0.9), (0.85, 0.05, 0.08), (1.0, 0.6, 0.3)),
    4: ((0.03, 0.03, 0.035), None, (1.0, 0.75, 0.3)),          # black and gold
    5: (None, None, (0.6, 0.9, 1.0)),                            # all gold with diamonds
}


def rocket(lv):
    k = M()
    body_c, trim_c, win_c = LOOKS[lv]
    body = k.gold if body_c is None else pbr('body%d' % lv, body_c, rough=0.18, coat=1.0, metal=0.15)
    trim = k.gold if trim_c is None else pbr('trim%d' % lv, trim_c, rough=0.14, coat=1.0, metal=0.3)
    win = pbr('win%d' % lv, win_c, rough=0.02, coat=1.0, metal=0.2, emit=win_c, emit_str=0.6)
    prof = [(0.0, -1.45), (0.42, -1.45), (0.56, -1.15), (0.64, -0.4), (0.62, 0.35), (0.52, 0.9), (0.0, 1.0)]
    revolve(prof, body, 96)
    revolve([(0.53, 0.86), (0.44, 1.2), (0.3, 1.55), (0.14, 1.82), (0.0, 1.92)], trim, 96)
    # trim bands
    torus(0.645, 0.035, (0, 0, -0.35), k.gold)
    torus(0.6, 0.03, (0, 0, 0.55), k.gold)
    # three fins
    for i in range(3):
        a = i * 2 * math.pi / 3 + math.pi / 2
        f = cube((0.07, 0.62, 0.9), (0.78 * math.cos(a), 0.78 * math.sin(a), -1.1), m=trim, bevel=0.03)
        f.rotation_euler = (math.radians(-12), 0, a + math.pi / 2)
    # porthole facing the camera
    w = sphere(0.24, (0, -0.56, 0.15), 48, 24, win)
    w.scale = (1, 0.42, 1)
    torus(0.26, 0.05, (0, -0.6, 0.15), k.gold, (math.radians(90), 0, 0))
    cone(0.36, 0.24, 0.32, (0, 0, -1.6), m=pbr('noz', (0.3, 0.3, 0.33), metal=1.0, rough=0.3))
    if lv == 5:
        from gifts2 import gem
        for i in range(8):
            a = i * 2 * math.pi / 8
            gem(k.diamond, 0.06, (0.65 * math.cos(a), 0.65 * math.sin(a), -0.35), (0, math.pi / 2, a))


if __name__ == '__main__':
    for lv in LOOKS:
        studio(int(os.environ.get('SIZE', '384')))
        rocket(lv)
        shoot('room_rocket_%d' % lv, -8, 6, pad=0.95)

"""Synthesised gift sounds (no samples, no licences): python3 gift_sounds.py <out_dir>"""
import sys, os, wave
import numpy as np

SR = 22050
rng = np.random.default_rng(7)


def t(d):
    return np.arange(int(SR * d)) / SR


def env(n, a=0.005, r=0.3, d=None):
    """attack / exponential release envelope over n samples"""
    x = np.arange(n) / SR
    e = np.minimum(1, x / max(a, 1e-4))
    return e * np.exp(-x / r)


def tone(f, d, wave_='sine', a=0.005, r=0.3, harm=(1,), vib=0):
    x = t(d)
    ph = 2 * np.pi * f * x + (vib * np.sin(2 * np.pi * 5.5 * x) if vib else 0)
    if wave_ == 'sine':
        s = sum(np.sin(ph * h) / (i + 1) for i, h in enumerate(harm))
    elif wave_ == 'saw':
        s = sum(np.sin(ph * k) / k for k in range(1, 12))
    elif wave_ == 'square':
        s = sum(np.sin(ph * k) / k for k in range(1, 12, 2))
    return s * env(len(x), a, r)


def bell(f, d=1.6, r=0.6):
    x = t(d)
    s = np.zeros_like(x)
    for m, amp, rr in ((1, 1, r), (2.76, .5, r * .6), (5.4, .25, r * .4), (8.93, .12, r * .3)):
        s += amp * np.sin(2 * np.pi * f * m * x) * np.exp(-x / rr)
    return s * np.minimum(1, x / .002)


def noise(d):
    return rng.standard_normal(int(SR * d))


def lowpass(s, k):
    k = max(1, int(k))
    return np.convolve(s, np.ones(k) / k, mode='same')


def highpass(s, k):
    return s - lowpass(s, k)


def place(total, parts):
    """parts: list of (start_seconds, signal)"""
    out = np.zeros(int(SR * total))
    for st, s in parts:
        i = int(st * SR)
        j = min(len(out), i + len(s))
        if i < len(out):
            out[i:j] += s[: j - i]
    return out


def sweep(f0, f1, d, wave_='sine'):
    x = t(d)
    f = f0 * (f1 / f0) ** (x / d)
    ph = 2 * np.pi * np.cumsum(f) / SR
    if wave_ == 'saw':
        return sum(np.sin(ph * k) / k for k in range(1, 10))
    return np.sin(ph)


def reverb(s, amt=.3):
    out = s.copy()
    for dl, g in ((0.031, .5), (0.047, .4), (0.071, .3), (0.113, .22), (0.17, .15)):
        k = int(dl * SR)
        out[k:] += g * amt * s[:-k]
    return out


N = {}  # note frequencies
for i, nm in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']):
    for o in range(2, 8):
        N[f'{nm}{o}'] = 440 * 2 ** ((i - 9) / 12 + (o - 4))

S = {}


def snd(fn):
    S[fn.__name__] = fn
    return fn


@snd
def g_chime():
    return reverb(place(1.6, [(i * .09, bell(N[n], 1.3, .45) * .5) for i, n in enumerate(['E6', 'G#6', 'B6', 'E7'])]), .5)


@snd
def g_sparkle():
    parts = [(i * .035, bell(f, .6, .18) * .25) for i, f in enumerate(np.geomspace(1400, 5200, 24))]
    shimmer = highpass(noise(1.2), 4) * np.exp(-t(1.2) / .4) * .05
    return reverb(place(1.6, parts + [(0, shimmer)]), .6)


@snd
def g_kiss():
    n = noise(.18)
    n = lowpass(n, 3) * np.exp(-t(.18) / .05)
    pop = tone(700, .08, r=.02) * .6
    mwah = tone(320, .35, 'saw', a=.04, r=.12, vib=1.5) * .25
    return reverb(place(.9, [(0, n * .6), (.12, pop), (.2, lowpass(mwah, 6))]), .3)


@snd
def g_heart():
    def thump():
        x = t(.22)
        return np.sin(2 * np.pi * (55 + 40 * np.exp(-x / .03)) * x) * np.exp(-x / .07)
    beats = [(0, thump()), (.2, thump() * .7), (.75, thump()), (.95, thump() * .7)]
    glow = sum(bell(N[n], 1.4, .5) * .12 for n in ('C6', 'E6', 'G6'))
    return reverb(place(1.8, beats + [(.4, glow)]), .4)


@snd
def g_clink():
    clink = bell(2900, .6, .25) * .5 + bell(3650, .6, .2) * .35
    fizz = highpass(noise(1.0), 3) * .06 * (rng.random(int(SR)) > .97) * 8
    fizz = fizz * np.exp(-t(1.0) / .5) * .4
    return reverb(place(1.3, [(0, clink), (.05, clink * .6), (.15, fizz)]), .35)


@snd
def g_champagne():
    pop = place(.1, [(0, lowpass(noise(.06), 2) * np.exp(-t(.06) / .012) * 1.2), (0, tone(180, .1, r=.03))])
    fizz = highpass(noise(1.4), 3) * (rng.random(int(SR * 1.4)) > .95) * .35 * np.exp(-t(1.4) / .7)
    pour = lowpass(noise(1.0), 20) * .25 * np.exp(-t(1.0) / .6)
    return reverb(place(1.7, [(0, pop), (.1, fizz), (.12, pour), (1.0, bell(2900, .5, .2) * .3)]), .3)


@snd
def g_coins():
    parts = []
    for i in range(26):
        f = rng.uniform(3000, 5200)
        parts.append((i * .045 + rng.uniform(0, .02), bell(f, .35, .08) * rng.uniform(.15, .3)))
    return reverb(place(1.6, parts), .3)


@snd
def g_party():
    horn = lowpass(tone(520, .5, 'saw', a=.02, r=.4, vib=4) * .3, 3) + lowpass(tone(780, .5, 'saw', a=.02, r=.4, vib=4) * .2, 3)
    pops = [(.45 + i * .08, lowpass(noise(.05), 2) * np.exp(-t(.05) / .01) * .5) for i in range(6)]
    tune = [(.6 + i * .12, tone(N[n], .2, 'square', r=.08) * .12) for i, n in enumerate(['C6', 'E6', 'G6', 'C7'])]
    return reverb(place(1.5, [(0, horn)] + pops + tune), .3)


@snd
def g_fanfare():
    notes = [('G4', 0, .14), ('C5', .16, .14), ('E5', .32, .14), ('G5', .48, .5), ('E5', 1.0, .14), ('G5', 1.16, .9)]
    parts = []
    for n, st, d in notes:
        s = lowpass(tone(N[n], d + .2, 'saw', a=.03, r=d + .1) * .22, 4) + lowpass(tone(N[n] / 2, d + .2, 'saw', a=.03, r=d + .1) * .12, 4)
        parts.append((st, s))
    cym = highpass(noise(1.2), 2) * np.exp(-t(1.2) / .5) * .08
    return reverb(place(2.4, parts + [(1.16, cym)]), .5)


@snd
def g_firework():
    whistle = sweep(600, 2400, .7) * np.linspace(.05, .25, int(SR * .7))
    bang = lowpass(noise(.6), 6) * np.exp(-t(.6) / .12) * 1.0 + np.sin(2 * np.pi * 60 * t(.6)) * np.exp(-t(.6) / .1) * .6
    crackle = np.zeros(int(SR * 1.2))
    for _ in range(60):
        i = rng.integers(0, len(crackle) - 200)
        crackle[i:i + 120] += highpass(rng.standard_normal(120), 2) * np.exp(-np.arange(120) / 20) * rng.uniform(.1, .4)
    return reverb(place(2.4, [(0, whistle), (.7, bang), (.85, crackle)]), .5)


@snd
def g_engine():
    d = 2.2
    x = t(d)
    rpm = 40 + 120 * np.clip(np.sin(np.pi * x / d * 1.2), 0, 1) ** 2
    ph = 2 * np.pi * np.cumsum(rpm) / SR
    s = sum(np.sin(ph * k) / k for k in range(1, 14)) * .3
    s += lowpass(noise(d), 4) * .08 * (rpm / 160)
    s = lowpass(s, 3) * np.minimum(1, x / .1) * np.minimum(1, (d - x) / .3)
    return s


@snd
def g_boat():
    horn = lowpass(tone(110, 1.4, 'saw', a=.08, r=2) * .3 + tone(138.6, 1.4, 'saw', a=.08, r=2) * .2, 6)
    horn *= np.minimum(1, (1.4 - t(1.4)) / .2)
    waves = lowpass(noise(2.4), 60) * (0.5 + 0.5 * np.sin(2 * np.pi * .7 * t(2.4))) * .6
    return reverb(place(2.4, [(0, horn), (0, waves)]), .5)


@snd
def g_heli():
    d = 2.2
    x = t(d)
    chop = (np.sin(2 * np.pi * 11 * x) > .6).astype(float)
    s = lowpass(noise(d), 10) * chop * .7 + np.sin(2 * np.pi * 70 * x) * chop * .2
    return s * np.minimum(1, x / .4) * np.minimum(1, (d - x) / .4)


@snd
def g_jet():
    d = 2.4
    x = t(d)
    roar = lowpass(noise(d), 5) * .5
    whine = sweep(900, 1500, d) * .08
    e = np.exp(-((x - 1.1) / .55) ** 2)
    return (roar + whine) * e


@snd
def g_rocket():
    d = 2.6
    x = t(d)
    rumble = lowpass(noise(d), 25) * 1.2 * np.minimum(1, x / .3)
    hiss = highpass(noise(d), 3) * .1 * np.minimum(1, x / .5)
    rise = sweep(120, 900, d) * .12
    s = (rumble + hiss + rise) * np.minimum(1, (d - x) / .5)
    return reverb(s, .3)


@snd
def g_roar():
    d = 1.8
    x = t(d)
    f = 70 + 50 * np.sin(np.pi * x / d)
    ph = 2 * np.pi * np.cumsum(f) / SR
    growl = sum(np.sin(ph * k) / k for k in range(1, 20)) * (1 + .5 * np.sin(2 * np.pi * 28 * x))
    breath = lowpass(noise(d), 3) * .4
    s = lowpass(growl * .3 + breath, 4) * np.sin(np.pi * np.clip(x / d, 0, 1)) ** .5
    return reverb(s, .5)


@snd
def g_phoenix():
    screech = sweep(2600, 1200, .7, 'saw') * .12 * np.exp(-t(.7) / .4)
    screech = lowpass(screech, 2)
    fire = lowpass(noise(1.6), 8) * .35 * np.sin(np.pi * np.clip(t(1.6) / 1.6, 0, 1))
    wings = [(0.7 + i * .25, lowpass(noise(.15), 12) * np.exp(-t(.15) / .05) * .6) for i in range(3)]
    return reverb(place(2.0, [(0, fire), (.1, screech)] + wings), .5)


@snd
def g_bells():
    seq = ['G5', 'E5', 'C5', 'G4', 'C5', 'E5', 'G5', 'C6']
    return reverb(place(2.6, [(i * .22, bell(N[n], 1.6, .7) * .35) for i, n in enumerate(seq)]), .6)


@snd
def g_musicbox():
    seq = ['C6', 'E6', 'G6', 'C7', 'G6', 'E6', 'F6', 'A6', 'C7']
    return reverb(place(2.4, [(i * .2, bell(N[n], 1.0, .35) * .3) for i, n in enumerate(seq)]), .6)


@snd
def g_harp():
    seq = ['C5', 'E5', 'G5', 'B5', 'D6', 'E6', 'G6', 'B6', 'D7']
    parts = [(i * .06, tone(N[n], 1.2, r=.5, harm=(1, 2, 3)) * .15) for i, n in enumerate(seq)]
    wings = [(1.0 + i * .2, lowpass(noise(.12), 10) * np.exp(-t(.12) / .04) * .4) for i in range(2)]
    return reverb(place(1.8, parts + wings), .6)


@snd
def g_sip():
    parts = []
    for i in range(12):
        f = rng.uniform(500, 1100)
        x = t(.06)
        parts.append((i * .05 + rng.uniform(0, .02), np.sin(2 * np.pi * f * (1 + 2 * x) * x) * np.exp(-x / .015) * .4))
    ahh = lowpass(tone(240, .4, 'saw', a=.05, r=.2) * .15, 8)
    return reverb(place(1.2, parts + [(.7, ahh)]), .3)


@snd
def g_boombox():
    beat = []
    for i in range(8):
        x = t(.2)
        kick = np.sin(2 * np.pi * (50 + 80 * np.exp(-x / .02)) * x) * np.exp(-x / .08)
        beat.append((i * .25, kick * .8))
        if i % 2:
            beat.append((i * .25, highpass(noise(.08), 2) * np.exp(-t(.08) / .02) * .25))
    bass = [(i * .5, lowpass(tone(N[n], .45, 'saw', r=.3) * .18, 4)) for i, n in enumerate(['C3', 'C3', 'D#3', 'G2'])]
    return place(2.1, beat + bass)


def write(path, s):
    s = s / (np.max(np.abs(s)) + 1e-9) * .85
    fade = int(SR * .03)
    s[-fade:] *= np.linspace(1, 0, fade)
    data = (s * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'out'
    os.makedirs(out, exist_ok=True)
    for name, fn in S.items():
        write(os.path.join(out, name + '.wav'), fn())
        print('wrote', name)

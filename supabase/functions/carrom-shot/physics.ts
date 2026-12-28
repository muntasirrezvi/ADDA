// Carrom shot physics. A line-for-line copy of simulateCarrom() in app/lib/screens/carrom.dart:
// same constants, same order of operations, plain 64-bit floats, so phones and server agree.
// Keep both in step when either changes.

export const kCoinR = 0.027;
export const kStrikerR = 0.036;
export const kPocketR = 0.043;
export const kPocketInset = 0.047;
export const kBaseline = 0.845;
export const kLineFrom = 0.22, kLineTo = 0.78;
export const kMaxSpeed = 0.35 + 2.9;
const pockets: [number, number][] = [
  [kPocketInset, kPocketInset], [1 - kPocketInset, kPocketInset],
  [kPocketInset, 1 - kPocketInset], [1 - kPocketInset, 1 - kPocketInset],
];

export type Coin = { i: number; c: string; x: number; y: number };
type Body = { id: number; c: string; x: number; y: number; vx: number; vy: number; r: number; m: number; on: boolean };

export function strikerY(player: number): number {
  return player === 0 ? kBaseline : 1 - kBaseline;
}

export function simulate(coins: Coin[], player: number, sx: number, vx: number, vy: number) {
  const bodies: Body[] = coins.map((c) => ({ id: c.i, c: c.c, x: Number(c.x), y: Number(c.y), vx: 0, vy: 0, r: kCoinR, m: 1, on: true }));
  const s: Body = { id: -1, c: "s", x: sx, y: strikerY(player), vx, vy, r: kStrikerR, m: 1.6, on: true };
  bodies.push(s);
  const dt = 1 / 240;
  const potted: number[] = [];
  let foul = false;
  let frames = 0;
  for (let step = 0; step < 240 * 12; step++) {
    let moving = false;
    for (const b of bodies) {
      if (!b.on) continue;
      const v = Math.sqrt(b.vx * b.vx + b.vy * b.vy);
      if (v < 0.004) {
        b.vx = 0;
        b.vy = 0;
        continue;
      }
      moving = true;
      const nv = Math.max(0.0, v - 0.45 * dt) * (1 - 0.25 * dt);
      b.vx *= nv / v;
      b.vy *= nv / v;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
    }
    for (const b of bodies) {
      if (!b.on) continue;
      for (const p of pockets) {
        const dx = b.x - p[0], dy = b.y - p[1];
        if (dx * dx + dy * dy < kPocketR * kPocketR) {
          b.on = false;
          if (b.id < 0) foul = true;
          else potted.push(b.id);
          break;
        }
      }
    }
    for (const b of bodies) {
      if (!b.on) continue;
      if (b.x < b.r) {
        b.x = b.r;
        b.vx = -b.vx * 0.72;
      } else if (b.x > 1 - b.r) {
        b.x = 1 - b.r;
        b.vx = -b.vx * 0.72;
      }
      if (b.y < b.r) {
        b.y = b.r;
        b.vy = -b.vy * 0.72;
      } else if (b.y > 1 - b.r) {
        b.y = 1 - b.r;
        b.vy = -b.vy * 0.72;
      }
    }
    for (let i = 0; i < bodies.length; i++) {
      const a = bodies[i];
      if (!a.on) continue;
      for (let j = i + 1; j < bodies.length; j++) {
        const b = bodies[j];
        if (!b.on) continue;
        const dx = b.x - a.x, dy = b.y - a.y;
        const min = a.r + b.r;
        const d2 = dx * dx + dy * dy;
        if (d2 >= min * min || d2 === 0) continue;
        // go back to the instant they touched, bounce there, then play out the rest of the step
        const wx = b.vx - a.vx, wy = b.vy - a.vy;
        const ww = wx * wx + wy * wy, dw = dx * wx + dy * wy;
        let back = 0.0;
        if (dw < 0 && ww > 0) {
          back = (dw + Math.sqrt(dw * dw - ww * (d2 - min * min))) / ww;
          if (back < 0 || back > dt) back = 0;
        }
        a.x -= a.vx * back;
        a.y -= a.vy * back;
        b.x -= b.vx * back;
        b.y -= b.vy * back;
        const cx = b.x - a.x, cy = b.y - a.y;
        const d = Math.sqrt(cx * cx + cy * cy);
        const nx = cx / d, ny = cy / d;
        const rel = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rel < 0) {
          const jj = -(1 + 0.9) * rel / (1 / a.m + 1 / b.m);
          a.vx -= jj * nx / a.m;
          a.vy -= jj * ny / a.m;
          b.vx += jj * nx / b.m;
          b.vy += jj * ny / b.m;
        }
        a.x += a.vx * back;
        a.y += a.vy * back;
        b.x += b.vx * back;
        b.y += b.vy * back;
        // still overlapping (a coin was put back on top of another): push apart
        const ex = b.x - a.x, ey = b.y - a.y;
        const e = Math.sqrt(ex * ex + ey * ey);
        if (e > 0 && e < min) {
          const over = (min - e) / (a.m + b.m) / e;
          a.x -= ex * over * b.m;
          a.y -= ey * over * b.m;
          b.x += ex * over * a.m;
          b.y += ey * over * a.m;
        }
        moving = true;
      }
    }
    if (step % 4 === 0) frames++;
    if (!moving && step > 10) break;
  }
  frames++;
  return {
    coins: bodies.filter((b) => b.id >= 0 && b.on).map((b) => ({ i: b.id, x: Number(b.x.toFixed(5)), y: Number(b.y.toFixed(5)) })),
    potted,
    foul,
    ms: Math.round(frames * 1000 / 60),
  };
}

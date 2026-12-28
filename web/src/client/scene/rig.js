import { Vector3, MathUtils } from "three";

const TAU = Math.PI * 2;
const { clamp, smoothstep } = MathUtils;

export const wrap = (a) => a - TAU * Math.round(a / TAU);

// Framings are blended by these angles and never by the points they look at: such a point can pass
// right by the lens, which flips the picture round in a frame.
export function aimAt(pos, look) {
  const x = look.x - pos.x;
  const y = look.y - pos.y;
  const z = look.z - pos.z;
  return { yaw: Math.atan2(-x, -z), pitch: Math.atan2(y, Math.hypot(x, z)), reach: Math.hypot(x, y, z) };
}

// Takes `r` of the time (at most half) to get up to speed and `r` to slow down, evenly between.
export const ramp = (r) => {
  const v = 1 / (1 - r);
  const half = (t) => (t < r ? v * r * (t / r) ** 3 * (1 - t / r / 2) : v * (t - r / 2));
  return (t) => (t <= 0 ? 0 : t >= 1 ? 1 : t < 0.5 ? half(t) : 1 - half(1 - t));
};

// The short way round, but when both are about as long, the one that faces where the camera goes.
export function turned(from, to) {
  const short = wrap(to.yaw - from.yaw);
  const long = short - Math.sign(short) * Math.PI * 2;
  if (Math.abs(long) - Math.abs(short) > 0.35) return short;
  const way = Math.atan2(from.pos.x - to.pos.x, from.pos.z - to.pos.z);
  return Math.cos(from.yaw + short / 2 - way) >= Math.cos(from.yaw + long / 2 - way) ? short : long;
}

// Each shape of screen frames a place from somewhere else, so a route's first or last waypoint can
// lie behind the camera. Those that would turn it back on itself are left out.
export function onward(points) {
  const back = (a, b, c) => (b.x - a.x) * (c.x - b.x) + (b.z - a.z) * (c.z - b.z) < 0;
  while (points.length > 2 && back(...points)) points.splice(1, 1);
  while (points.length > 2 && back(...points.slice(-3))) points.splice(-2, 1);
  return points;
}

// Carries the camera after the director's plan on critically damped springs, so bends are rounded
// off and a move cut short by another keeps its momentum.
export class Rig {
  constructor() {
    this.pos = new Vector3();
    this.vel = new Vector3();
    this.yaw = 0;
    this.pitch = 0;
    this.fov = 40;
    this.rate = { yaw: 0, pitch: 0, fov: 0, roll: 0 };
    this.roll = 0;
    this.gait = 0;
    this.steps = 0;
  }

  cut(plan) {
    this.pos.copy(plan.pos);
    this.vel.set(0, 0, 0);
    this.yaw = plan.yaw;
    this.pitch = plan.pitch;
    this.fov = plan.fov;
    this.roll = this.gait = 0;
    this.rate = { yaw: 0, pitch: 0, fov: 0, roll: 0 };
  }

  // The exact solution, not a step towards it, so every frame rate sees the same move.
  spring(o, k, rates, to, w, dt) {
    const d = o[k] - to;
    const c = rates[k] + w * d;
    const e = Math.exp(-w * dt);
    o[k] = to + (d + c * dt) * e;
    rates[k] = (rates[k] - w * c * dt) * e;
  }

  // Returns true when a foot comes down.
  follow(plan, dt, turn = 12) {
    if (dt <= 0) return false;
    for (const k of ["x", "y", "z"]) this.spring(this.pos, k, this.vel, plan.pos[k], 13, dt);
    this.spring(this, "yaw", this.rate, plan.yaw, turn, dt);
    this.spring(this, "pitch", this.rate, plan.pitch, turn, dt);
    this.spring(this, "fov", this.rate, plan.fov, 13, dt);
    const ahead = -this.vel.x * Math.sin(this.yaw) - this.vel.z * Math.cos(this.yaw);
    this.spring(this, "roll", this.rate, clamp(ahead * this.rate.yaw * 0.0022, -0.035, 0.035), 5, dt);
    this.gait += (smoothstep(Math.hypot(this.vel.x, this.vel.z), 0.6, 3.2) - this.gait) * (1 - Math.exp(-dt * 7));
    const was = Math.floor(this.steps);
    if (this.gait > 0.05) this.steps += dt * (1.9 + 0.5 * this.gait);
    return Math.floor(this.steps) > was && this.gait > 0.3;
  }
}

import test from "node:test";
import assert from "node:assert/strict";
import { Vector3 } from "three";
import { Rig, aimAt, onward, ramp, turned, wrap } from "../src/client/scene/rig.js";

const V = (...a) => new Vector3(...a);
const deg = (a) => (a * 180) / Math.PI;
const framing = (pos, look, fov = 50) => ({ pos, ...aimAt(pos, look), fov });

test("an ease starts and ends without a jolt and gets all the way there", () => {
  for (const r of [0.24, 0.42, 0.5]) {
    const e = ramp(r);
    assert.equal(e(0), 0);
    assert.equal(e(1), 1);
    assert.ok(Math.abs(e(0.5) - 0.5) < 1e-9);
    let before = 0;
    let speed = 0;
    for (let i = 1; i <= 1000; i++) {
      const now = e(i / 1000);
      assert.ok(now >= before);
      assert.ok(Math.abs(now - before - speed) < 1e-4, `a jolt at ${i / 1000} with a ramp of ${r}`);
      speed = now - before;
      before = now;
    }
    assert.ok(speed < 1e-5);
  }
});

test("a turn goes the short way, or the way the camera is walking when both are about as long", () => {
  const north = framing(V(0, 2, 0), V(0, 2, -5));
  const east = framing(V(4, 2, 0), V(9, 2, 0));
  assert.ok(Math.abs(deg(turned(north, east)) + 90) < 1e-6);
  const south = (x) => framing(V(x, 2, 0), V(x, 2, 5));
  assert.ok(turned(north, south(-6)) > 0);
  assert.ok(turned(north, south(6)) < 0);
});

test("a waypoint already behind the camera is left out", () => {
  const start = V(0, 2, 0);
  const end = V(0, 2, -10);
  assert.deepEqual(onward([start, V(0, 2, 3), V(1, 2, -5), end]), [start, V(1, 2, -5), end]);
  assert.deepEqual(onward([start, V(0, 2, 3), end]), [start, end]);
});

test("the rig follows the same path however fast the screen is", () => {
  const from = framing(V(0, 2, 0), V(0, 2, -5));
  const to = framing(V(6, 2, 4), V(6, 2, 9), 40);
  const at = (fps) => {
    const rig = new Rig();
    rig.cut(from);
    for (let i = 0; i < fps / 2; i++) rig.follow(to, 1 / fps);
    return rig;
  };
  const slow = at(20);
  const fast = at(120);
  assert.ok(slow.pos.distanceTo(fast.pos) < 1e-6);
  assert.ok(Math.abs(slow.yaw - fast.yaw) < 1e-9);
});

test("passing the point it looks at never flips the camera", () => {
  const from = framing(V(0, 2, 0), V(0, 2, -5));
  const to = framing(V(0, 2, -12), V(0, 2, -5));
  const turn = turned(from, to);
  const ease = ramp(0.42);
  const rig = new Rig();
  const plan = { ...from, pos: from.pos.clone() };
  rig.cut(plan);
  let fastest = 0;
  for (let i = 1; i <= 150; i++) {
    const k = ease(Math.min(1, i / 144));
    plan.pos.lerpVectors(from.pos, to.pos, k);
    plan.yaw = from.yaw + turn * k;
    const was = rig.yaw;
    rig.follow(plan, 1 / 60);
    fastest = Math.max(fastest, Math.abs(rig.yaw - was) * 60);
  }
  assert.ok(deg(fastest) < 150, `turned at ${deg(fastest)} degrees a second`);
  assert.ok(Math.abs(wrap(rig.yaw - to.yaw)) < 0.01);
});

// Turns the web game's battle scene into the pictures the app plays: one background per camera
// shot, and one sheet per shot holding its soldiers, digits, smoke and sparks, with a JSON file
// saying where each picture sits. Run it with `npm run build`; it writes to app/assets/battle.
import { reseed } from "./page.mjs";
import { createCanvas, ImageData } from "@napi-rs/canvas";
import createGL from "gl";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import path from "node:path";
import * as THREE from "three";
import { World, loadProps } from "../../../web/src/client/scene/world.js";
import { Army, loadSoldier } from "../../../web/src/client/scene/army.js";
import { Fx } from "../../../web/src/client/scene/fx.js";
import { Director } from "../../../web/src/client/scene/director.js";
import { SIDES } from "../../../web/src/client/scene/palette.js";
import { glyph } from "../../../web/src/client/scene/type3d.js";

const APP = process.env.APP_ROOT;
const OUT = path.join(APP, "assets/battle");
const PREVIEW = process.env.PREVIEW;
const W = 720;
const H = 1600;
// Room around the frame for the camera to drift and shake in.
const MX = 44;
const MY = 96;
const SS = 2;
const SHEET = 2048;
const PAD = 2;

const gl = createGL((W + MX * 2) * SS, (H + MY * 2) * SS, { alpha: true, antialias: false, preserveDrawingBuffer: true }, { contextType: "webgl2" });
const canvas = { width: gl.drawingBufferWidth, height: gl.drawingBufferHeight, style: {}, addEventListener() {}, removeEventListener() {}, getContext: () => gl };
const renderer = new THREE.WebGLRenderer({ canvas, context: gl, alpha: true, antialias: false });
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.1;
renderer.setPixelRatio(SS);

const stage = {
  scene: new THREE.Scene(), camera: new THREE.PerspectiveCamera(40, W / H, 0.1, 1200),
  renderer, hooks: [], restores: [], timeScale: 1, aspect: W / H, inset: { top: 0, bottom: 0, side: 0 },
};
const data = (f) => `data:application/octet-stream;base64,${readFileSync(path.join(APP, "../web/models", f)).toString("base64")}`;
const props = await loadProps(data("props.glb"));
const world = new World(stage);
world.dress(props);
const army = new Army(stage, await loadSoldier(data("soldier.glb")));
const fx = new Fx(stage, world);
const quiet = new Proxy({}, { get: () => () => {} });
const director = new Director({ stage, world, army, fx, sfx: quiet });
for (const o of [fx.fire.mesh, fx.smoke.mesh, fx.debris, fx.craters, world.ember]) o.visible = false;

const cam = stage.camera;
const { scene } = stage;
const V = (x, y, z) => new THREE.Vector3(x, y, z);

function aimCamera(name) {
  const s = director.shotFor(name);
  cam.position.copy(s.pos);
  cam.fov = s.fov;
  cam.aspect = W / H;
  cam.lookAt(s.look);
  cam.clearViewOffset();
  cam.updateProjectionMatrix();
  cam.updateMatrixWorld(true);
  const m = cam.matrixWorld.elements;
  const f = H / 2 / Math.tan(THREE.MathUtils.degToRad(s.fov / 2));
  return { pos: s.pos.toArray(), right: [m[0], m[1], m[2]], up: [m[4], m[5], m[6]], fwd: [-m[8], -m[9], -m[10]], f };
}

function project(c, p) {
  const d = [p.x - c.pos[0], p.y - c.pos[1], p.z - c.pos[2]];
  const dot = (a) => a[0] * d[0] + a[1] * d[1] + a[2] * d[2];
  const z = dot(c.fwd);
  return { x: W / 2 + (c.f * dot(c.right)) / z, y: H / 2 - (c.f * dot(c.up)) / z, z };
}

// Renders a window of the frame (in frame pixels) and returns premultiplied RGBA, averaged down.
function grab(x, y, w, h, { alpha = true } = {}) {
  cam.setViewOffset(W, H, x, y, w, h);
  renderer.setViewport(0, 0, w, h);
  renderer.setScissorTest(false);
  renderer.setClearColor(0x000000, alpha ? 0 : 1);
  renderer.clear();
  const back = scene.background;
  if (alpha) scene.background = null;
  renderer.render(scene, cam);
  scene.background = back;
  const sw = w * SS;
  const sh = h * SS;
  const px = new Uint8Array(sw * sh * 4);
  gl.readPixels(0, 0, sw, sh, gl.RGBA, gl.UNSIGNED_BYTE, px);
  const out = new Float32Array(w * h * 4);
  for (let j = 0; j < sh; j++) {
    const oy = h - 1 - Math.floor(j / SS);
    for (let i = 0; i < sw; i++) {
      const o = (oy * w + Math.floor(i / SS)) * 4;
      const s = (j * sw + i) * 4;
      for (let k = 0; k < 4; k++) out[o + k] += px[s + k];
    }
  }
  const n = SS * SS;
  for (let i = 0; i < out.length; i++) out[i] /= n;
  return { w, h, px: out };
}

function toCanvas(img) {
  const c = createCanvas(img.w, img.h);
  const id = new ImageData(img.w, img.h);
  for (let i = 0; i < img.px.length; i += 4) {
    const a = img.px[i + 3];
    const k = a > 0 ? 255 / a : 0;
    for (let j = 0; j < 3; j++) id.data[i + j] = Math.min(255, Math.round(img.px[i + j] * k));
    id.data[i + 3] = Math.round(a);
  }
  c.getContext("2d").putImageData(id, 0, 0);
  return c;
}

function trim(img) {
  let x0 = img.w;
  let y0 = img.h;
  let x1 = -1;
  let y1 = -1;
  for (let y = 0; y < img.h; y++) {
    for (let x = 0; x < img.w; x++) {
      if (img.px[(y * img.w + x) * 4 + 3] < 4) continue;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
  }
  if (x1 < 0) return null;
  const w = x1 - x0 + 1;
  const h = y1 - y0 + 1;
  const px = new Float32Array(w * h * 4);
  for (let y = 0; y < h; y++) px.set(img.px.subarray(((y + y0) * img.w + x0) * 4, ((y + y0) * img.w + x0 + w) * 4), y * w * 4);
  return { w, h, px, x: x0, y: y0 };
}

// ---- what is on screen ------------------------------------------------------------------------

const armyParts = [...army.soldiers.map((s) => s.root), army.helmets.me, army.helmets.opp, army.rifles, army.bands, army.shadows];
const always = new Set([world.hemi, world.sun, world.fill, world.flash]);

const cannonOf = (side) => world.cannons[side].group;
const dressing = scene.children.filter((o) => o === world.props || [cannonOf("me"), cannonOf("opp"), world.flags.me.group, world.flags.opp.group].includes(o)
  || (o.isInstancedMesh && !armyParts.includes(o) && ![fx.debris, fx.craters].includes(o)) || o.isLineSegments);
const scenery = [world.sky, world.ground, ...dressing, ...scene.children.filter((o) => o.isMesh && o.material?.isMeshBasicMaterial && o.renderOrder === -5)];

function only(list) {
  for (const o of scene.children) if (!always.has(o)) o.visible = false;
  for (const o of list) o.visible = true;
}

// ---- the soldiers -----------------------------------------------------------------------------

const tick = (dt) => army.update(dt, 0);

function calm(s) {
  s.respawn(0);
  s.pos.copy(s.home);
  s.set("idle");
  s.aiming = false;
  s.stance(0);
  s.act.timeScale = 1;
  s.act.time = 0;
  s.look = s.lookNow = 0;
  s.lookT = 1e9;
  s.hurt = s.band = s.flash = s.lift = 0;
}

const zero = new THREE.Matrix4().makeScale(0, 0, 0);
function showParts(s, parts) {
  only([]);
  const i = army.soldiers.indexOf(s);
  const keep = (mesh, at, on) => {
    mesh.visible = on;
    for (let k = 0; k < mesh.count; k++) if (k !== at) mesh.setMatrixAt(k, zero);
    mesh.instanceMatrix.needsUpdate = true;
  };
  s.root.visible = parts.includes("body");
  keep(army.helmets[s.side], s.i, parts.includes("helmet"));
  keep(army.rifles, i, parts.includes("rifle"));
  keep(army.bands, i, parts.includes("body"));
  keep(army.shadows, i, parts.includes("shadow"));
}

class Sheet {
  constructor(name) {
    this.name = name;
    this.items = [];
  }

  // `ax`, `ay`: where the picture's top left sits relative to the point it is drawn at.
  add(img, ax, ay) {
    ax = Math.round(ax * 10) / 10;
    ay = Math.round(ay * 10) / 10;
    // A helmet at rest is the same picture frame after frame, so it is kept once.
    const key = createHash("sha1").update(`${img.w},${img.h}`).update(Uint8Array.from(img.px)).digest("hex");
    const same = this.items.findIndex((it) => it.key === key && Math.abs(it.ax - ax) < 0.6 && Math.abs(it.ay - ay) < 0.6);
    if (same >= 0) return same;
    this.items.push({ img, ax, ay, key });
    return this.items.length - 1;
  }

  pack() {
    // Skyline packing: each picture goes wherever it can sit lowest.
    let sky = [[0, 0, SHEET]];
    const order = [...this.items].sort((a, b) => b.img.h - a.img.h || b.img.w - a.img.w);
    for (const it of order) {
      const w = it.img.w + PAD;
      const h = it.img.h + PAD;
      let best = null;
      for (let i = 0; i < sky.length; i++) {
        const x = sky[i][0];
        if (x + w > SHEET) break;
        let y = 0;
        for (let k = i; k < sky.length && sky[k][0] < x + w; k++) y = Math.max(y, sky[k][1]);
        if (!best || y + h < best.y + h) best = { x, y };
      }
      it.x = best.x + PAD / 2;
      it.y = best.y + PAD / 2;
      const next = [];
      for (const [x, y, ww] of sky) {
        const end = x + ww;
        if (x < best.x) next.push([x, y, Math.min(end, best.x) - x]);
        if (end > best.x + w) next.push([Math.max(x, best.x + w), y, end - Math.max(x, best.x + w)]);
      }
      next.push([best.x, best.y + h, w]);
      sky = next.sort((a, b) => a[0] - b[0]);
    }
    this.w = Math.max(...this.items.map((it) => it.x + it.img.w)) + PAD / 2;
    this.h = Math.max(...this.items.map((it) => it.y + it.img.h)) + PAD / 2;
    if (this.h > SHEET) throw new Error(`${this.name}: the sheet is ${this.h} tall`);
    const c = createCanvas(this.w, this.h);
    const g = c.getContext("2d");
    for (const it of this.items) g.drawImage(toCanvas(it.img), it.x, it.y);
    this.canvas = c;
    return this.items.map((it) => [it.x, it.y, it.img.w, it.img.h, it.ax, it.ay]);
  }
}

// One soldier's clip as seen by a shot: a list of frames, each a list of pictures to draw in order.
function film(sheet, shot, s, frames, step, loose) {
  const home = project(shot, s.home);
  const m = shot.f / home.z;
  const box = [-3.4 * m, -4.2 * m, 6.8 * m, 5.6 * m].map(Math.round);
  const x = Math.round(home.x) + box[0];
  const y = Math.round(home.y) + box[1];
  const out = [];
  const shoot = (parts) => {
    showParts(s, parts);
    const t = trim(grab(x, y, box[2], box[3]));
    return t ? sheet.add(t, x + t.x - home.x, y + t.y - home.y) : null;
  };
  for (let k = 0; k < frames; k++) {
    if (k) step(k);
    tick(0);
    const pics = loose ? [["shadow"], ["body"], ["rifle"], ["helmet"]].map(shoot) : [shoot(["shadow", "body", "rifle", "helmet"])];
    tick(0);
    out.push(pics.filter((p) => p != null));
  }
  return out;
}

const run = (dt, by = 1 / 60) => {
  for (let t = 0; t < dt - 1e-6; t += by) tick(by);
};

const CLIPS = {
  idle: (sheet, shot, s, near) => {
    calm(s);
    const n = near ? 8 : 12;
    const dur = s.act.getClip().duration;
    return { fps: n / dur, loop: true, frames: film(sheet, shot, s, n, (k) => (s.act.time = (k * dur) / n)) };
  },
  raise: (sheet, shot, s) => {
    calm(s);
    s.aim(true);
    tick(0);
    return { fps: 15, loop: false, frames: film(sheet, shot, s, 6, () => run(1 / 15)) };
  },
  duck: (sheet, shot, s) => {
    calm(s);
    s.duck();
    s.act.timeScale = 1.3;
    return { fps: 12, loop: false, frames: film(sheet, shot, s, 14, () => run(1 / 12)) };
  },
  wound: (sheet, shot, s) => {
    calm(s);
    s.wound();
    return { fps: 12, loop: false, frames: film(sheet, shot, s, 12, () => run(1 / 12), true) };
  },
  hurt: (sheet, shot, s) => {
    calm(s);
    s.wound();
    run(2.5);
    const dur = s.act.getClip().duration;
    const n = 8;
    const at = s.act.time;
    s.act.timeScale = 0;
    return { fps: (n / dur) * 0.62, loop: true, frames: film(sheet, shot, s, n, (k) => (s.act.time = (at + (k * dur) / n) % dur), true) };
  },
  death: (sheet, shot, s) => {
    calm(s);
    s.kill(V(0.12, 0, s.sd.dir).normalize(), true);
    return { fps: 12, loop: false, frames: film(sheet, shot, s, 20, () => run(1 / 12), true) };
  },
};

// ---- the scenery ------------------------------------------------------------------------------

function box(shot, side) {
  const z = SIDES[side].z;
  const pts = [];
  for (const x of [-4.3, 4.3]) for (const y of [-0.1, 3.2]) for (const dz of [-0.8, 0.8]) pts.push(project(shot, V(x, y, z + dz)));
  if (pts.some((p) => p.z < 0.5)) return null;
  const x0 = Math.max(-MX, Math.floor(Math.min(...pts.map((p) => p.x))));
  const x1 = Math.min(W + MX, Math.ceil(Math.max(...pts.map((p) => p.x))));
  const y0 = Math.max(-MY, Math.floor(Math.min(...pts.map((p) => p.y))));
  const y1 = Math.min(H + MY, Math.ceil(Math.max(...pts.map((p) => p.y))));
  return x1 - x0 < 8 || y1 - y0 < 8 ? null : [x0, y0, x1 - x0, y1 - y0];
}

// Whatever stands between the camera and a squad, drawn again over the soldiers.
function cover(shot, side) {
  const z = SIDES[side].z;
  const s = Math.sign(shot.pos[2] - z);
  const b = box(shot, side);
  if (!b) return null;
  only(dressing);
  renderer.clippingPlanes = [new THREE.Plane(V(0, 0, s), -s * z - 0.35)];
  const t = trim(grab(...b));
  renderer.clippingPlanes = [];
  return t && { ...t, x: b[0] + t.x, y: b[1] + t.y };
}

const digit = new THREE.Mesh(glyph("0", 0.95, 0.3), director.hot);
scene.add(digit);
function digits(sheet) {
  const c = aimCamera("home");
  const at = V(0, 6, -4);
  const p = project(c, at);
  const m = c.f / p.z;
  const zoom = 96 / m;
  digit.position.copy(at);
  digit.lookAt(cam.position);
  digit.scale.setScalar(zoom);
  const n = 72;
  const out = [..."0123456789"].map((ch) => {
    only([digit]);
    digit.geometry = glyph(ch, 0.95, 0.3);
    const t = trim(grab(Math.round(p.x) - n, Math.round(p.y) - n, n * 2, n * 2));
    return sheet.add(t, t.x - n, t.y - n);
  });
  return { sprites: out, per: 96 };
}

// The web's own spark and smoke textures. The web adds sparks up in linear light, so their fade
// is carried into the picture for a plain additive draw to match.
function dots(sheet) {
  const px = (c, fn) => {
    const { width: w, height: h } = c;
    const d = c.getContext("2d").getImageData(0, 0, w, h).data;
    const out = new Float32Array(w * h * 4);
    for (let i = 0; i < out.length; i += 4) {
      const [r, g, b, a] = fn(d[i], d[i + 1], d[i + 2], d[i + 3] / 255);
      out.set([r * a, g * a, b * a, a * 255], i);
    }
    return { w, h, px: out };
  };
  const glow = px(fx.fire.mat.uniforms.map.value.image, (r, g, b, a) => [r, g, b, Math.pow(a, 1 / 2.2)]);
  // The light an explosion throws around it: soft to its very edge, since it is drawn large.
  const soft = createCanvas(64, 64);
  soft.getContext("2d").fillRect(0, 0, 64, 64);
  let at = 0;
  const light = px(soft, () => {
    const x = ((at % 64) - 31.5) / 32;
    const y = (Math.floor(at++ / 64) - 31.5) / 32;
    return [255, 255, 255, Math.max(0, 1 - x * x - y * y) ** 3];
  });
  const puff = px(fx.smoke.mat.uniforms.map.value.image, (r, g, b, a) => [r, g, b, a]);
  // A bank of smoke is several puffs in one picture, so a smoke screen takes few layers.
  const bank = [0, 1].map(() => {
    const c = createCanvas(256, 192);
    const g = c.getContext("2d");
    const src = fx.smoke.mat.uniforms.map.value.image;
    for (let i = 0; i < 9; i++) {
      const r = 84 + Math.random() * 40;
      g.globalAlpha = 0.75;
      g.save();
      g.translate(62 + Math.random() * 132, 62 + Math.random() * 68);
      g.rotate(Math.random() * 6.28);
      g.drawImage(src, -r / 2, -r / 2, r, r);
      g.restore();
    }
    return px(c, (r2, g2, b2, a) => [r2, g2, b2, a]);
  });
  const mid = (img) => sheet.add(img, -img.w / 2, -img.h / 2);
  const chip = createCanvas(16, 16);
  const g = chip.getContext("2d");
  g.fillStyle = "#fff";
  g.beginPath();
  for (const [i, [x, y]] of [[2, 5], [8, 1], [14, 5], [13, 12], [7, 15], [2, 11]].entries()) (i ? g.lineTo(x, y) : g.moveTo(x, y));
  g.fill();
  g.fillStyle = "rgba(90,90,90,0.8)";
  g.beginPath();
  for (const [i, [x, y]] of [[8, 8], [14, 5], [13, 12], [7, 15]].entries()) (i ? g.lineTo(x, y) : g.moveTo(x, y));
  g.fill();
  return { glow: mid(glow), light: mid(light), puff: mid(puff), bank: bank.map(mid), chip: mid(px(chip, (r, g2, b, a) => [r, g2, b, a])) };
}

// A crater lies on the ground, so it is pictured from the shot that shows it.
function crater(sheet, shot, side) {
  const at = V(0, 0.03, SIDES[side].z - SIDES[side].dir * 0.2);
  const p = project(shot, at);
  const m = shot.f / p.z;
  only([fx.craters]);
  fx.craters.count = 1;
  fx.craters.setMatrixAt(0, new THREE.Matrix4().makeTranslation(at.x, at.y, at.z));
  fx.craters.instanceMatrix.needsUpdate = true;
  const r = Math.ceil(m * 1.2);
  const t = trim(grab(Math.round(p.x) - r, Math.round(p.y) - r, r * 2, r * 2));
  return { sprite: sheet.add(t, t.x - r, t.y - r), per: m };
}

function gunFilm(sheet, shot, side) {
  const c = world.cannons[side];
  const at = c.group.position;
  const p = project(shot, at);
  const m = shot.f / p.z;
  const b = [-2 * m, -2.6 * m, 4 * m, 3.4 * m].map(Math.round);
  const x = Math.round(p.x) + b[0];
  const y = Math.round(p.y) + b[1];
  const shoot = (aim, recoil) => {
    c.pivot.rotation.x = -aim;
    c.barrel.position.z = -recoil * 0.35;
    only([c.group]);
    const t = trim(grab(x, y, b[2], b[3]));
    return sheet.add(t, x + t.x - p.x, y + t.y - p.y);
  };
  const out = {
    x: p.x, y: p.y,
    raise: [0.35, 0.42, 0.49, 0.55, 0.59, 0.62].map((a) => shoot(a, 0)),
    fire: [1, 0.68, 0.42, 0.24, 0.12, 0.04].map((r) => shoot(0.62, r)),
  };
  c.pivot.rotation.x = -c.aim;
  c.barrel.position.z = 0;
  return out;
}

const muzzle = (side) => {
  const c = world.cannons[side];
  c.pivot.rotation.x = -0.62;
  const m = world.muzzle(side);
  c.pivot.rotation.x = -c.aim;
  return { pos: m.pos.toArray(), dir: m.dir.toArray() };
};

// ---- the shots --------------------------------------------------------------------------------

const SHOTS = {
  home: { me: ["idle", "raise"], opp: ["idle", "raise"] },
  launch: { me: ["raise"], opp: ["idle"], gun: "me" },
  enemyFront: { opp: ["idle", "duck", "wound", "hurt", "death"], crater: "opp" },
  sky: { me: ["raise"] },
  homeFront: { me: ["idle", "duck", "wound", "hurt", "death"], crater: "me" },
};
const LOOKS = [2, 1];

mkdirSync(OUT, { recursive: true });
if (PREVIEW) mkdirSync(PREVIEW, { recursive: true });
const book = { w: W, h: H, mx: MX, my: MY, muzzle: { me: muzzle("me"), opp: muzzle("opp") }, shots: {} };
let bytes = 0;
let mem = 0;
const save = (f, buf) => {
  writeFileSync(path.join(OUT, f), buf);
  bytes += buf.length;
};

for (const name of [process.env.SHOT]) {
  const want = SHOTS[name];
  reseed(7);
  const shot = aimCamera(name);
  const sheet = new Sheet(name);

  only(want.gun ? scenery.filter((o) => o !== cannonOf(want.gun)) : scenery);
  const back = grab(-MX, -MY, W + MX * 2, H + MY * 2, { alpha: false });
  const plate = toCanvas(back);
  save(`${name}.webp`, await plate.encode("webp", 88));
  mem += plate.width * plate.height * 4;

  const entry = { cam: shot, squads: {} };
  for (const side of ["opp", "me"]) {
    if (!want[side]) continue;
    const z = SIDES[side].z;
    const spots = army.squad(side).map((s) => {
      const p = project(shot, s.home);
      return [p.x, p.y, p.z].map((v) => Math.round(v * 100) / 100);
    });
    const looks = LOOKS.map((i) => {
      const s = army.squad(side)[i];
      const clips = Object.fromEntries(want[side].map((c) => [c, CLIPS[c](sheet, shot, s, !!want.crater)]));
      return { depth: project(shot, s.home).z, clips };
    });
    const c = cover(shot, side);
    entry.squads[side] = { z, spots, looks, cover: c ? [sheet.add(c, 0, 0), c.x, c.y] : null };
  }
  if (want.gun) entry.gun = gunFilm(sheet, shot, want.gun);
  if (want.crater) entry.crater = crater(sheet, shot, want.crater);
  entry.dots = dots(sheet);
  aimCamera(name);
  entry.digits = digits(sheet);
  entry.sprites = sheet.pack();
  save(`${name}_sheet.webp`, await sheet.canvas.encode("webp", 90));
  mem += sheet.w * sheet.h * 4;
  book.shots[name] = entry;
  console.log(name.padEnd(11), "sheet", `${sheet.w}x${sheet.h}`, sheet.items.length, "pictures");
  if (PREVIEW) {
    writeFileSync(path.join(PREVIEW, `${name}.png`), await plate.encode("png"));
    writeFileSync(path.join(PREVIEW, `${name}_sheet.png`), await sheet.canvas.encode("png"));
    for (const s of army.soldiers) calm(s);
    tick(0);
    aimCamera(name);
    only([...scenery, ...armyParts]);
    writeFileSync(path.join(PREVIEW, `${name}_true.png`), await toCanvas(grab(0, 0, W, H, { alpha: false })).encode("png"));
  }
}
console.log(`           ${(bytes / 1e3).toFixed(0)} KB on disk, ${(mem / 1e6).toFixed(1)} MB once opened`);
writeFileSync(process.env.PART, JSON.stringify(book));
process.exit(0);

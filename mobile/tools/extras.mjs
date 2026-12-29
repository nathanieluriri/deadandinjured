// Exports what the web game builds in code: the trench rooms, flags, planes, hands, digits and rank kit.
// Needs `npm ci` in web/ and Playwright's Chromium. Run: node mobile/tools/extras.mjs
import { createRequire } from "node:module";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const web = new URL("../../web/", import.meta.url).pathname;
const { build } = createRequire(join(web, "package.json"))("esbuild");
const { chromium } = createRequire(import.meta.url)("playwright");
const load = (name) => import(pathToFileURL(createRequire(join(web, "package.json")).resolve(name)));
const { NodeIO } = await load("@gltf-transform/core");
const { ALL_EXTENSIONS } = await load("@gltf-transform/extensions");
const { weld, dedup, prune } = await load("@gltf-transform/functions");
const outDir = new URL("../assets/models/", import.meta.url).pathname;

const entry = `
import * as THREE from "three";
import { GLTFExporter } from "three/addons/exporters/GLTFExporter.js";
import { Network } from "./src/client/scene/network.js";
import { World } from "./src/client/scene/world.js";
import { SIDES } from "./src/client/scene/palette.js";
import { buildPlane } from "./src/client/scene/plane.js";
import { buildRps } from "./src/client/scene/rps.js";
import { WhiteFlag } from "./src/client/scene/whiteflag.js";
import { glyph, CodeBlocks } from "./src/client/scene/type3d.js";
import { rankKit, bandage } from "./src/client/scene/army.js";

const solid = new Map();
function plain(m) {
  if (solid.has(m)) return solid.get(m);
  const o = { color: m.color, map: m.map || null, vertexColors: m.vertexColors, side: m.side, transparent: m.transparent, alphaTest: m.alphaTest };
  const made = m.isMeshBasicMaterial ? new THREE.MeshBasicMaterial(o) : new THREE.MeshStandardMaterial({ ...o, roughness: m.roughness ?? 0.85, metalness: m.metalness ?? 0 });
  made.name = m.name;
  solid.set(m, made);
  return made;
}
function flat(o) {
  const n = new THREE.Group();
  n.name = o.name;
  n.position.copy(o.position); n.quaternion.copy(o.quaternion); n.scale.copy(o.scale);
  if (o.isMesh && o.geometry.attributes.position?.count) {
    let g = o.geometry.clone();
    if (o.isInstancedMesh) {
      const base = g.index ? g.toNonIndexed() : g;
      const c = base.attributes.position.count;
      const pos = new Float32Array(c * o.count * 3), nor = new Float32Array(c * o.count * 3), col = new Float32Array(c * o.count * 3);
      const m = new THREE.Matrix4(), t = new THREE.Color();
      for (let i = 0; i < o.count; i++) {
        o.getMatrixAt(i, m);
        const k = base.clone().applyMatrix4(m);
        pos.set(k.attributes.position.array, i * c * 3);
        nor.set(k.attributes.normal.array, i * c * 3);
        o.getColorAt(i, t);
        for (let v = 0; v < c; v++) col.set([t.r, t.g, t.b], (i * c + v) * 3);
      }
      g = new THREE.BufferGeometry();
      g.setAttribute("position", new THREE.BufferAttribute(pos, 3));
      g.setAttribute("normal", new THREE.BufferAttribute(nor, 3));
      g.setAttribute("color", new THREE.BufferAttribute(col, 3));
    }
    const mat = plain(o.material);
    if (o.isInstancedMesh) mat.vertexColors = true;
    if (!mat.map) g.deleteAttribute("uv");
    n.add(new THREE.Mesh(g, mat));
    n.children[0].name = (o.name || "part") + "_mesh";
  }
  for (const c of o.children) n.add(flat(c));
  return n;
}
async function save(objects) {
  const s = new THREE.Scene();
  for (const [name, o] of Object.entries(objects)) { o.name = name; s.add(flat(o)); }
  const glb = await new GLTFExporter().parseAsync(s, { binary: true, onlyVisible: false });
  const b = new Uint8Array(glb);
  let str = "";
  for (let i = 0; i < b.length; i += 32768) str += String.fromCharCode(...b.subarray(i, i + 32768));
  return btoa(str);
}
window.run = async () => {
  await document.fonts.ready;
  const out = {};
  const scene = new THREE.Scene();
  const net = new Network(scene);
  await net.build();
  net.roll([]);
  net.chalk("");
  net.bannerRoll.removeFromParent();
  net.tallyMesh.removeFromParent();
  net.plates.removeFromParent();
  net.touch.crates?.geometry.setDrawRange(0, Infinity);
  net.plates.visible = true;
  out.trench = await save({ trench: net.group });
  out.plates = await save({ plates: net.plates });
  for (const side of ["me", "opp"]) {
    const w = Object.create(World.prototype);
    w.scene = new THREE.Scene();
    const f = w.flag(SIDES[side]);
    f.cloth.name = "cloth";
    out["flag_" + side] = await save({ flag: f.group });
    const plane = buildPlane(SIDES[side].clay, side === "me" ? 0x2b2622 : 0xf2e8d8);
    plane.userData.prop.name = "prop";
    out["plane_" + side] = await save({ plane });
    const cb = new CodeBlocks(new THREE.Scene(), side);
    cb.blocks.forEach((b, i) => { b.name = "block" + i; b.scale.setScalar(1); b.clear(); });
    cb.group.position.set(0, 0, 0);
    out["crate_" + side] = await save({ crate: cb.group });
  }
  const hands = buildRps(new THREE.Scene(), SIDES);
  for (const side of ["me", "opp"]) {
    const { rock, paper, scissors, fist, group } = hands[side];
    Object.assign(rock, { name: "rock" }); paper.name = "paper"; scissors.name = "scissors"; fist.name = "fist";
    out["hands_" + side] = await save({ hands: group });
  }
  const white = new WhiteFlag(new THREE.Scene(), "me");
  white.group.position.set(0, 0, 0);
  white.cloth.name = "cloth";
  out.white_flag = await save({ white: white.group });
  const ink = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: 0.4, name: "glyph" });
  const digits = {};
  for (let d = 0; d < 10; d++) {
    digits["shell" + d] = new THREE.Mesh(glyph(String(d), 0.95, 0.3), ink);
    digits["ink" + d] = new THREE.Mesh(glyph(String(d), 0.4, 0.09), ink);
  }
  out.digits = await save(digits);
  const kit = rankKit(1);
  for (const m of Object.values(kit)) { m.position.set(0, 0, 0); m.visible = true; }
  out.ranks = await save({ ...kit, bandage: new THREE.Mesh(bandage(), new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.8 })) });
  return out;
};`;

const { outputFiles } = await build({
  stdin: { contents: entry, resolveDir: web, loader: "js" },
  bundle: true, write: false, format: "iife", loader: { ".json": "json" },
  plugins: [{ name: "open", setup: (b) => b.onLoad({ filter: /scene\/army\.js$/ }, ({ path }) => ({ contents: `${readFileSync(path, "utf8")}\nexport { rankKit, bandage };`, loader: "js" })) }],
});
const page = await (await chromium.launch()).newPage();
page.on("pageerror", (e) => console.log("error", e.message));
const css = readFileSync(join(web, "src/client/index.html"), "utf8").match(/@font-face\s*{[^}]*}/g) || [];
await page.route("http://game.test/**", (r) => {
  const path = new URL(r.request().url()).pathname;
  if (path === "/") return r.fulfill({ contentType: "text/html", body: `<style>@font-face{font-family:"Stardos Stencil";font-weight:700;src:url(/fonts/stardos-stencil-700.woff2)}@font-face{font-family:Caveat;font-weight:700;src:url(/fonts/caveat-700.woff2)}@font-face{font-family:"Courier Prime";font-weight:700;src:url(/fonts/courier-prime-700.woff2)}${css.join("")}</style><b style="font-family:Stardos Stencil">a</b><b style="font-family:Caveat">a</b><b style="font-family:Courier Prime">a</b>` });
  const file = join(web, "static", path);
  return existsSync(file) ? r.fulfill({ path: file }) : r.fulfill({ status: 404 });
});
await page.goto("http://game.test/");
await page.addScriptTag({ content: outputFiles[0].text });
for (const [name, data] of Object.entries(await page.evaluate(() => window.run()))) {
  const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
  const doc = await io.readBinary(new Uint8Array(Buffer.from(data, "base64")));
  for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) {
    for (const key of ["COLOR_0"]) {
      const a = p.getAttribute(key);
      if (!a || a.getComponentType() !== 5126) continue;
      const n = a.getElementSize();
      const to = new Uint8Array(a.getCount() * n);
      a.getArray().forEach((v, i) => { to[i] = Math.round(Math.max(0, Math.min(1, v)) * 255); });
      a.setArray(to).setNormalized(true);
    }
  }
  await doc.transform(weld(), dedup(), prune({ keepAttributes: true, keepLeaves: true }));
  const bytes = Buffer.from(await io.writeBinary(doc));
  writeFileSync(join(outDir, `${name}.glb`), bytes);
  console.log(name, `${Math.round(bytes.length / 1024)} KB`);
}
await page.context().browser().close();

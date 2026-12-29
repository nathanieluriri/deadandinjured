// Turns the web game's models and code-built scenery into plain GLB files for the app.
// Needs `npm ci` in web/ first. Run from anywhere: node mobile/tools/models.mjs
import { createRequire } from "node:module";
import { mkdirSync, readFileSync } from "node:fs";
import { fileURLToPath, pathToFileURL } from "node:url";

const web = new URL("../../web/", import.meta.url);
const req = createRequire(new URL("package.json", web));
const load = (name) => import(pathToFileURL(req.resolve(name)));
const { Document, NodeIO } = await load("@gltf-transform/core");
const { ALL_EXTENSIONS } = await load("@gltf-transform/extensions");
const { dequantize, prune } = await load("@gltf-transform/functions");
const { MeshoptDecoder } = await load("meshoptimizer");
const THREE = await import(new URL("node_modules/three/build/three.module.js", web));
const { World } = await import(new URL("src/client/scene/world.js", web));
const { SIDES } = await import(new URL("src/client/scene/palette.js", web));

const out = new URL("../assets/models/", import.meta.url);
mkdirSync(out, { recursive: true });
await MeshoptDecoder.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ "meshopt.decoder": MeshoptDecoder });
const read = async (name) => {
  const doc = await io.read(fileURLToPath(new URL(`models/${name}.glb`, web)));
  await doc.transform(dequantize());
  for (const e of doc.getRoot().listExtensionsUsed()) e.dispose();
  return doc;
};
const write = async (doc, name) => {
  await io.write(fileURLToPath(new URL(`${name}.glb`, out)), doc);
  let tris = 0;
  for (const m of doc.getRoot().listMeshes()) for (const p of m.listPrimitives()) tris += (p.getIndices() || p.getAttribute("POSITION")).getCount() / 3;
  console.log(name, `${Math.round(tris)} triangles`);
};

// The same dressing of props on every phone.
let seed = 7;
Math.random = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), seed | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};

// The uniforms live in the web's army.js, which does not export them.
const army = readFileSync(new URL("src/client/scene/army.js", web), "utf8");
const constant = (name) => {
  const m = army.match(new RegExp(`^const ${name} = ([^;]+);`, "m"));
  if (!m) throw new Error(`army.js no longer has ${name}`);
  return new Function(`return ${m[1]}`)();
};
const UNIFORM = constant("UNIFORM");
const RIFLE = constant("RIFLE");

function bytes(doc, colors) {
  const a = new Uint8Array(colors.length * 3);
  colors.forEach((c, i) => a.set([c.r, c.g, c.b].map((v) => Math.min(255, Math.round(v * 255))), i * 3));
  return doc.createAccessor().setType("VEC3").setNormalized(true).setArray(a).setBuffer(doc.getRoot().listBuffers()[0]);
}

// A still pose made from the first moment of Idle with some bones turned, saved as a clip.
function pose(doc, name, bendIt) {
  const root = doc.getRoot();
  const idle = root.listAnimations().find((a) => a.getName() === "Idle");
  const objects = new Map(root.listNodes().map((n) => [n, new THREE.Object3D()]));
  for (const [n, o] of objects) {
    o.position.fromArray(n.getTranslation());
    o.quaternion.fromArray(n.getRotation());
    o.scale.fromArray(n.getScale());
    for (const c of n.listChildren()) o.add(objects.get(c));
  }
  for (const ch of idle.listChannels()) {
    const o = objects.get(ch.getTargetNode());
    const v = ch.getSampler().getOutput().getElement(0, []);
    const to = { translation: o.position, rotation: o.quaternion, scale: o.scale }[ch.getTargetPath()];
    to?.fromArray(v);
  }
  const top = [...objects.values()].find((o) => !o.parent);
  const named = (n) => objects.get(root.listNodes().find((x) => x.getName() === n));
  const turned = new Set();
  bendIt({
    bend(n, angle) {
      const o = named(n);
      o.quaternion.multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), angle));
      turned.add(o);
    },
    aim(n, next, to) {
      const o = named(n);
      top.updateMatrixWorld(true);
      const child = next ? named(next) : o.children[0];
      const from = new THREE.Vector3().setFromMatrixPosition(child.matrixWorld).sub(new THREE.Vector3().setFromMatrixPosition(o.matrixWorld)).normalize();
      const turn = new THREE.Quaternion().setFromUnitVectors(from, to.normalize());
      const parent = o.parent.getWorldQuaternion(new THREE.Quaternion());
      o.quaternion.premultiply(parent).premultiply(turn).premultiply(parent.clone().invert());
      turned.add(o);
    },
  });
  const buffer = root.listBuffers()[0];
  const acc = (type, a) => doc.createAccessor().setType(type).setArray(new Float32Array(a)).setBuffer(buffer);
  const times = acc("SCALAR", [0, 1]);
  const clip = doc.createAnimation(name);
  for (const ch of idle.listChannels()) {
    const o = objects.get(ch.getTargetNode());
    const path = ch.getTargetPath();
    const v = { translation: o.position, rotation: o.quaternion, scale: o.scale }[path].toArray();
    const sampler = doc.createAnimationSampler().setInput(times).setOutput(acc(path === "rotation" ? "VEC4" : "VEC3", [...v, ...v]));
    clip.addSampler(sampler).addChannel(doc.createAnimationChannel().setTargetNode(ch.getTargetNode()).setTargetPath(path).setSampler(sampler));
  }
}

// Skin stays white in a primitive of its own, so the app can tint each man's.
for (const side of ["me", "opp"]) {
  const doc = await read("soldier");
  const root = doc.getRoot();
  const node = (n) => root.listNodes().find((x) => x.getName() === n);
  const paints = { ...UNIFORM[side], ...RIFLE, 0: 0xffffff };
  const mat = (name, rough, metal = 0) => doc.createMaterial(name).setRoughnessFactor(rough).setMetallicFactor(metal);
  const cloth = mat("cloth", 0.74);
  const finish = { soldier: cloth, helmet: mat("helmet", 0.6), rifle: mat("rifle", 0.45, 0.25) };
  for (const mesh of root.listMeshes()) {
    const prim = mesh.listPrimitives()[0];
    const part = prim.getAttribute("_PART");
    const parts = Array.from({ length: part.getCount() }, (_, i) => Math.round(part.getScalar(i)));
    prim.setAttribute("COLOR_0", bytes(doc, parts.map((p) => new THREE.Color(paints[p] ?? 0xff00ff)))).setAttribute("_PART", null);
    const owner = root.listNodes().find((n) => n.getMesh() === mesh).getName();
    prim.setMaterial(finish[owner]);
    if (owner !== "soldier") continue;
    const idx = prim.getIndices().getArray();
    const split = { skin: [], cloth: [] };
    for (let i = 0; i < idx.length; i += 3) split[parts[idx[i]] === 0 ? "skin" : "cloth"].push(idx[i], idx[i + 1], idx[i + 2]);
    const indices = (a) => doc.createAccessor().setType("SCALAR").setArray(new Uint16Array(a)).setBuffer(root.listBuffers()[0]);
    const skin = prim.clone().setMaterial(mat("skin", 0.74)).setIndices(indices(split.skin));
    prim.setIndices(indices(split.cloth));
    mesh.addPrimitive(skin);
  }
  pose(doc, "HandsUp", (b) => {
    for (const [k, sign] of [["L", 1], ["R", -1]]) {
      b.aim(`UpperArm.${k}`, `LowerArm.${k}`, new THREE.Vector3(0.72 * sign, 0.62, 0.12));
      b.aim(`LowerArm.${k}`, null, new THREE.Vector3(0.1 * sign, 1, 0.12));
    }
  });
  pose(doc, "Hurt", (b) => {
    b.bend("Abdomen", 0.42);
    b.bend("Neck", 0.2);
  });
  node("Head").addChild(node("helmet"));
  node("Index1.R").addChild(node("rifle"));
  await doc.transform(prune({ keepAttributes: true }));
  await write(doc, `soldier_${side}`);
}

const props = new THREE.Group();
for (const n of (await read("props")).getRoot().listNodes()) {
  if (!n.getMesh()) continue;
  const p = n.getMesh().listPrimitives()[0];
  const g = new THREE.BufferGeometry();
  for (const [k, name] of [["position", "POSITION"], ["normal", "NORMAL"], ["color", "COLOR_0"]]) {
    const a = p.getAttribute(name);
    const f = new Float32Array(a.getCount() * 3);
    for (let i = 0; i < a.getCount(); i++) f.set(a.getElement(i, []).slice(0, 3), i * 3);
    g.setAttribute(k, new THREE.BufferAttribute(f, 3));
  }
  g.setIndex([...p.getIndices().getArray()]);
  const m = new THREE.Mesh(g);
  m.name = n.getName();
  m.position.fromArray(n.getTranslation());
  m.quaternion.fromArray(n.getRotation());
  m.scale.fromArray(n.getScale());
  props.add(m);
}

const make = (build) => {
  const w = Object.create(World.prototype);
  w.scene = new THREE.Scene();
  build(w);
  return w.scene;
};

async function scenery(name, scene, { unlit = false } = {}) {
  const doc = new Document();
  const buffer = doc.createBuffer();
  const top = doc.createScene(name);
  const mats = new Map();
  const material = (m) => {
    if (!mats.has(m)) {
      const c = m.color;
      const made = doc.createMaterial(name).setBaseColorFactor([c.r, c.g, c.b, 1]).setRoughnessFactor(m.roughness ?? 1).setMetallicFactor(m.metalness ?? 0).setDoubleSided(m.side === THREE.DoubleSide);
      if (unlit) made.setExtension("KHR_materials_unlit", doc.createExtension(ALL_EXTENSIONS.find((E) => E.EXTENSION_NAME === "KHR_materials_unlit")).createUnlit());
      mats.set(m, made);
    }
    return mats.get(m);
  };
  const add = (o, parent) => {
    const node = doc.createNode(o.name).setTranslation(o.position.toArray()).setRotation(o.quaternion.toArray()).setScale(o.scale.toArray());
    parent.addChild(node);
    if (o.isMesh) {
      const copies = o.isInstancedMesh ? o.count : 1;
      let g = o.geometry.clone();
      if (o.material.flatShading) {
        if (g.index) g = g.toNonIndexed();
        g.computeVertexNormals();
      }
      const n = g.attributes.position.count;
      const pos = new Float32Array(n * copies * 3);
      const nor = new Float32Array(n * copies * 3);
      const m = new THREE.Matrix4();
      for (let i = 0; i < copies; i++) {
        const c = g.clone();
        if (o.isInstancedMesh) {
          o.getMatrixAt(i, m);
          c.applyMatrix4(m);
        }
        pos.set(c.attributes.position.array, i * n * 3);
        if (c.attributes.normal) nor.set(c.attributes.normal.array, i * n * 3);
      }
      const acc = (type, array, norm = false) => doc.createAccessor().setType(type).setArray(array).setNormalized(norm).setBuffer(buffer);
      const prim = doc.createPrimitive().setMaterial(material(o.material)).setAttribute("POSITION", acc("VEC3", pos));
      if (g.attributes.normal) prim.setAttribute("NORMAL", acc("VEC3", nor));
      const col = o.material.vertexColors && g.attributes.color;
      if (col) prim.setAttribute("COLOR_0", col.array instanceof Uint8Array ? acc("VEC3", col.array.slice(), true) : acc("VEC3", new Float32Array(col.array)));
      if (g.index) {
        const src = g.index.array;
        const idx = new (n * copies > 65535 ? Uint32Array : Uint16Array)(src.length * copies);
        for (let i = 0; i < copies; i++) for (let k = 0; k < src.length; k++) idx[i * src.length + k] = src[k] + i * n;
        prim.setIndices(acc("SCALAR", idx));
      }
      node.setMesh(doc.createMesh(o.name).addPrimitive(prim));
    }
    for (const c of o.children) add(c, node);
  };
  for (const o of scene.children) if (!o.isLine) add(o, top);
  await write(doc, name);
}

await scenery("ground", make((w) => w.terrain()));
await scenery("props", make((w) => { w.dress(props); w.trees(); w.wire(); }));
await scenery("mountains", make((w) => w.mountains()), { unlit: true });
for (const side of ["me", "opp"]) {
  await scenery(`cannon_${side}`, make((w) => { w.cannon(SIDES[side]).pivot.name = "barrel"; }));
}

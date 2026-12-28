// Bundles render.mjs with the web game's own scene code, runs it once per camera shot, and joins
// the parts into app/assets/battle. PREVIEW=<folder> also writes PNGs to look at.
import { build } from "esbuild";
import { spawn } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const bundle = path.join(here, "node_modules", ".pictures.mjs");
const app = path.resolve(here, "../..");
const shots = ["home", "launch", "enemyFront", "sky", "homeFront"];

await build({
  entryPoints: [path.join(here, "render.mjs")],
  outfile: bundle,
  bundle: true, format: "esm", platform: "node", target: "node20",
  nodePaths: [path.join(here, "node_modules")],
  external: ["gl", "@napi-rs/canvas"],
  loader: { ".json": "json" },
});
mkdirSync(path.join(app, "assets/battle"), { recursive: true });
const part = (s) => path.join(here, "node_modules", `.${s}.json`);
await Promise.all(shots.map((s) => new Promise((done, fail) => {
  const p = spawn(process.execPath, [bundle], { stdio: "inherit", env: { ...process.env, APP_ROOT: app, SHOT: s, PART: part(s) } });
  p.on("exit", (code) => (code ? fail(new Error(`${s} failed`)) : done()));
})));
const books = shots.map((s) => JSON.parse(readFileSync(part(s))));
const book = { ...books[0], shots: Object.assign({}, ...books.map((b) => b.shots)) };
writeFileSync(path.join(app, "assets/battle/battle.json"), JSON.stringify(book));

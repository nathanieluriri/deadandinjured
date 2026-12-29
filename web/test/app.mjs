// What the app adds to the API, over plain HTTP and sockets.
//   npx wrangler dev   (in another shell, with sql/002-app.sql applied locally)
//   node test/app.mjs [http://127.0.0.1:8787]
import assert from "node:assert/strict";

const BASE = process.argv[2] || "http://127.0.0.1:8787";
const tag = Date.now().toString(36).slice(-5);

async function call(path, { token, body, app = true } = {}) {
  const headers = { ...(app && { "X-Client": "app" }), ...(token && { Authorization: `Bearer ${token}` }) };
  const r = await fetch(BASE + path, body === undefined ? { headers } : { method: "POST", headers: { ...headers, "Content-Type": "application/json" }, body: JSON.stringify(body) });
  return { status: r.status, ...(await r.json()) };
}
const enlist = async (name) => (await call("/api/enlist", { body: { name } })).token;

const a = await enlist(`App${tag}`);
assert.match(a, /^[\w-]{20,}$/);
assert.equal((await call("/api/enlist", { body: { name: `Web${tag}` }, app: false })).token, undefined, "browsers never see a token");
assert.equal((await call("/api/me", { token: a })).player.name, `App${tag}`);
assert.equal((await call("/api/me")).player, null);
assert.equal((await call("/api/enlist", { body: { name: "F u c k" } })).status, 409);
assert.equal((await call("/api/app")).oldest, 1);
assert.equal((await call("/api/auth/google/token", { body: { token: "a.b.c" } })).status, 401);

const b = await enlist(`Foe${tag}`), c = await enlist(`Pal${tag}`);
assert.equal((await call("/api/report", { token: a, body: { name: `Foe${tag}`, reason: "rude" } })).ok, true);
assert.equal((await call("/api/block", { token: a, body: { name: `App${tag}` } })).status, 404);

const queue = (token) => {
  const ws = new WebSocket(`${BASE.replace(/^http/, "ws")}/ws/lobby`, { headers: { Authorization: `Bearer ${token}` } });
  const seen = [];
  ws.onmessage = (e) => seen.push(JSON.parse(e.data));
  return { ws, seen };
};
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const qa = queue(a);
await wait(500);
const qb = queue(b);
await wait(1200);
assert.ok(!qa.seen.some((m) => m.t === "matched"), "blocked soldiers are never paired");
assert.equal(qb.seen.at(-1).t, "queue");
const qc = queue(c);
await wait(1500);
assert.ok(qc.seen.some((m) => m.t === "matched"), "a third soldier is");
qa.ws.close();
qb.ws.close();

assert.equal((await call("/api/account/delete", { token: a, body: { name: "wrong" } })).status, 400);
assert.equal((await call("/api/account/delete", { token: a, body: { name: `App${tag}` } })).ok, true);
assert.equal((await call("/api/me", { token: a })).player, null);
console.log("ok");
process.exit(0);

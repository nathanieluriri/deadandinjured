// Plays seeded matches on the web's own engine and records them for the Dart port to replay.
// Run from anywhere: node mobile/tools/vectors.mjs
import { writeFileSync } from "node:fs";
import { gzipSync } from "node:zlib";
import * as R from "../../web/src/shared/rules.js";
import * as G from "../../web/src/shared/game.js";
import { Commander } from "../../web/src/client/ai.js";
import { DRILL_CODE, lesson } from "../../web/src/client/drill.js";

const MATCHES = 2000;
const WHOLE = 20;

export function seeded(seed) {
  let a = seed | 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), a | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const canon = (v) => {
  if (Array.isArray(v)) return `[${v.map(canon).join(",")}]`;
  if (v && typeof v === "object") return `{${Object.keys(v).filter((k) => v[k] !== undefined).sort().map((k) => `${JSON.stringify(k)}:${canon(v[k])}`).join(",")}}`;
  return JSON.stringify(v);
};
const hash = (s) => {
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 0x01000193);
  return h >>> 0;
};

const tally = {};
const count = (k) => { tally[k] = (tally[k] || 0) + 1; };

const LOOSE = [undefined, null, "111510", "junk", 7, {}, { crates: null }, { crates: "4", minutes: "15" }, { crates: 9.5, recon: 0 }, { crates: 2.5, minutes: 7, smoke: false }];

function play(n) {
  const r = seeded(n + 1);
  const pick = (a) => a[Math.floor(r() * a.length)];
  const orders = () => (r() < 0.2 ? pick(LOOSE) : R.randomOrders(r));
  const kind = pick(["friend", "friend", "quick", "computer"]);
  let now = 1.7e12 + n * 1000;
  const make = { code: "ABCDE", host: { id: "a", name: "Alpha" }, now, timers: kind !== "computer" };
  if (kind === "quick") Object.assign(make, { guest: { id: "b", name: "Bravo" }, offers: [orders(), orders()] });
  else make.orders = orders();
  const g = G.newGame(structuredClone(make));
  const steps = [];
  const run = (op) => {
    let out;
    if (op.op === "join") out = G.join(g, op.id, op.name, op.now);
    else if (op.op === "act") out = G.act(g, op.seat, op.msg, op.now);
    else if (op.op === "tick") out = { events: G.tick(g, op.now, seeded(op.seed)) };
    else { G.shiftClocks(g, op.ms); out = { events: [] }; }
    const seen = { events: out.events, state: g, views: [0, 1].map((s) => (g.p[s] ? G.view(g, s, op.now) : null)), wake: G.nextWake(g), closest: G.closest(g) };
    for (const [, e] of out.events) count(e.t === "over" ? `over: ${e.reason} ${e.winner}` : e.t);
    if (out.error) count(`error: ${out.error}`);
    const step = { ...op, error: out.error ?? null, seat2: out.seat ?? null, check: hash(canon(seen)) };
    if (n < WHOLE) step.seen = seen;
    steps.push(structuredClone(JSON.parse(JSON.stringify(step))));
  };
  const act = (seat, msg) => run({ op: "act", seat, msg, now });
  const rush = r();
  let rematches = 2;

  if (r() < 0.05) act(1, { t: "leave" });
  run({ op: "join", id: "a", name: "Alpha", now });
  if (r() < 0.04) act(0, { t: "leave" });
  else if (r() < 0.04 && g.timers) run({ op: "tick", now: (now = g.deadline + 5), seed: 1 });
  run({ op: "join", id: "b", name: "Bravo", now });
  if (r() < 0.1) run({ op: "join", id: "c", name: "Charlie", now });

  for (let i = 0; i < 160; i++) {
    now += Math.floor(r() * (rush < 0.4 ? 40000 : 6000));
    const wake = G.nextWake(g);
    if (wake != null && now >= wake) { run({ op: "tick", now, seed: Math.floor(r() * 1e9) }); continue; }
    if (r() < 0.03) { run({ op: "shift", now, ms: Math.floor(r() * 20000) }); continue; }
    if (r() < 0.02) { act(pick([0, 1]), pick([{ t: "nope" }, {}, null, { t: "deploy", code: "1123" }, { t: "pick", pick: "well" }, { t: "fire", guess: 1234 }, { t: "rematch" }, { t: "power", kind: "nuke" }])); continue; }
    if (r() < 0.004) { act(pick([0, 1]), { t: "leave" }); continue; }
    if (g.phase === "supply") act(pick([0, 1]), { t: "pick", pick: pick(R.RPS) });
    else if (g.phase === "deploy") act(pick([0, 1]), { t: "deploy", code: R.randomCode(r) });
    else if (g.phase === "battle") {
      const seat = r() < 0.95 ? g.turn : 1 - g.turn;
      if (r() < 0.35) {
        const p = { t: "power", kind: pick(R.POWERS) };
        if (p.kind !== "smoke" && r() < 0.95) p.digit = r() < 0.5 ? String(Math.floor(r() * 10)) : Math.floor(r() * 11);
        if (p.kind === "sniper" && r() < 0.95) p.pos = pick([0, 1, 2, 3, "2", 4, null, 1.5]);
        act(seat, p);
      } else {
        const theirs = g.p[1 - seat].secret;
        const x = r();
        let guess = R.randomCode(r);
        if (x < 0.06 || (g.lastStand && x < 0.5)) guess = theirs;
        else if (x < 0.2) guess = pick(R.allCodes().filter((c) => R.score(c, theirs).dead === 3));
        act(seat, { t: "fire", guess });
      }
    } else if (g.phase === "over") {
      if (!rematches || r() < 0.3) break;
      const seat = pick([0, 1]);
      act(seat, r() < 0.5 ? { t: "rematch" } : { t: "rematch", orders: orders() });
      if (g.phase !== "over") rematches--;
    }
  }
  return { make: JSON.parse(JSON.stringify(make)), steps };
}

function duel(n) {
  const r = seeded(9000 + n);
  const level = ["recruit", "sergeant", "general"][n % 3];
  const ai = new Commander(level, seeded(n));
  const secret = R.randomCode(r);
  const allowed = R.randomOrders(r);
  const steps = [];
  for (let turn = 0; turn < 14; turn++) {
    const threat = Math.floor(r() * 4);
    const supplies = Math.floor(r() * 4);
    const power = ai.choosePower(supplies, threat, turn, allowed);
    if (power && power.kind !== "smoke") {
      const args = { digit: power.digit, ...(power.kind === "sniper" ? { pos: power.pos } : {}) };
      const result = power.kind === "recon" ? secret.includes(args.digit) : secret[args.pos] === args.digit;
      ai.learnPower({ kind: power.kind, args, result });
    }
    const guess = ai.guess();
    const s = R.score(guess, secret);
    const v = r() < 0.1 ? { miss: true } : r() < 0.2 && s.dead < 4 ? { guess, hits: s.dead + s.injured } : { guess, ...s };
    ai.learn(v);
    steps.push({ threat, supplies, power, guess, v, left: ai.cands.length });
    if (s.dead === 4) break;
  }
  return { level, seed: n, secret, allowed, steps };
}

function drill() {
  const g = G.newDrill({ name: "Alpha", now: 5000, secret: DRILL_CODE, mine: "3478" });
  const marks = new Map();
  const steps = [];
  const see = (move) => steps.push(JSON.parse(JSON.stringify({ move, marks: Object.fromEntries(marks), state: g, lesson: lesson(G.view(g, 0, 5000), marks) })));
  const act = (msg) => { G.act(g, 0, msg, 5000); see(msg); };
  see(null);
  for (const guess of ["1234", "5678", "6782"]) act({ t: "fire", guess });
  act({ t: "power", kind: "recon", digit: "9" });
  G.drillSmoke(g);
  see({ t: "drillSmoke" });
  act({ t: "power", kind: "smoke" });
  act({ t: "fire", guess: "5901" });
  for (const d of ["5", "0", "1"]) marks.set(d, "in");
  see(null);
  act({ t: "power", kind: "sniper", digit: "0", pos: 1 });
  for (const guess of ["5091", "1905", "5019"]) act({ t: "fire", guess });
  return steps;
}

let sum = 0x811c9dc5;
for (const a of R.allCodes()) for (const b of R.allCodes()) { const s = R.score(a, b); sum = Math.imul(sum ^ (s.dead * 5 + s.injured), 0x01000193); }

const matches = Array.from({ length: MATCHES }, (_, n) => play(n));
console.log(tally);
const out = new URL("../packages/engine/test/vectors.json.gz", import.meta.url);
const data = gzipSync(JSON.stringify({ scores: sum >>> 0, matches, duels: Array.from({ length: 300 }, (_, n) => duel(n)), drill: drill() }), { level: 9 });
writeFileSync(out, data);
console.log(`${matches.length} matches, ${matches.reduce((a, m) => a + m.steps.length, 0)} moves, ${data.length} bytes`);

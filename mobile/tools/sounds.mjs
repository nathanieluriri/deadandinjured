// Renders the web game's synthesised sounds and score to files. Run: node tools/sounds.mjs
import { createRequire } from "node:module";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
const { chromium } = createRequire(import.meta.url)("playwright");

const root = new URL("..", import.meta.url).pathname;
const out = join(root, "assets/sounds");
rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });
const source = readFileSync(join(root, "../web/src/client/audio.js"), "utf8");

const jobs = [];
const add = (file, name, o = {}, sec = 2) => jobs.push({ file, name, o, sec });
for (let d = 0; d < 10; d++) add(`key${d}`, "key", { digit: String(d) }, 0.6);
for (let n = 0; n < 4; n++) {
  add(`boom${n}`, "boom", { n }, 2.2);
  add(`burst${n}`, "burst", { n }, 2);
  add(`toll${n}`, "toll", { n }, 4);
  add(`injured${n}`, "injured", { n }, 1.5);
}
for (let n = 0; n < 8; n++) add(`death${n}`, "death", { n }, 2);
for (let n = 0; n < 3; n++) {
  add(`impact${n}`, "impact", {}, 2);
  add(`drum${n}`, "drum", { n }, 1.2);
  add(`step${n}`, "step", {}, 0.5);
}
for (let id = 0; id < 6; id++) add(`taunt${id}`, "taunt", { id }, 2.5);
add("boom_far", "boom", { far: 1 }, 2.4);
add("impact_far", "impact", { far: 1 }, 2);
add("sniper_far", "sniper", { far: 0.45 }, 2.5);
add("misfire_far", "misfire", { far: 1 }, 1.6);
add("whistle_in", "whistle", { incoming: true, dur: 1.12 }, 1.6);
add("whistle_out", "whistle", { dur: 1.12 }, 1.6);
add("tick_hi", "tick", { hi: true }, 0.4);
add("tick_lo", "tick", { hi: false }, 0.4);
add("plane", "plane", { dur: 4.2 }, 5);
for (const [n, s] of Object.entries({
  thud: 1, siren: 4, stamp: 1.5, clack: 0.5, lock: 1.2, pop: 0.6, clash: 1.8, shatter: 1.5, misfire: 1.5, ricochet: 1.3, reinforce: 2,
  del: 0.4, error: 0.8, click: 0.4, paper: 0.8, paperOff: 0.8, knock: 0.6, ring: 2.6, crank: 1.6, morse: 1.6, unfurl: 1.5, hover: 0.3,
  rumble: 3, bugle: 2.5, radio: 1.5, aim: 1, recon: 1.5, yes: 1.2, no: 1.2, sniper: 2.4, smoke: 2.5, shutter: 0.8, flare: 2.5,
  fanfare: 5, taps: 7, horn: 4, found: 3,
})) add(n, n, {}, s);

const loops = [["music_menu", "menu", 96, 128], ["music_battle", "battle", 96, 64], ["music_tension", "tension", 112, 64]];

const page = await (await chromium.launch()).newPage();
page.on("console", (m) => console.log(m.text()));
await page.route("http://sounds.test/**", (r) =>
  r.fulfill(r.request().url().endsWith(".js") ? { contentType: "text/javascript", body: source } : { contentType: "text/html", body: "<body>" }));
await page.goto("http://sounds.test/");

const render = (job) => page.evaluate(async (job) => {
  const { Sfx } = await import("/audio.js");
  const rate = 44100;
  const loop = job.steps ? (60 / job.bpm / 4) * job.steps : 0;
  const lead = 1;
  const sec = job.steps ? loop * 2 + lead : job.ambient ? job.sec * 2 + lead : job.sec;
  const ctx = new OfflineAudioContext(1, Math.ceil(sec * rate), rate);
  let running = false;
  const wrapped = new Proxy(ctx, { get: (t, k) => (k === "state" ? "running" : k === "currentTime" && running ? sec : typeof t[k] === "function" ? t[k].bind(t) : t[k]) });
  window.AudioContext = function () { return wrapped; };
  const real = window.setInterval;
  window.setInterval = () => 0;
  const s = new Sfx();
  s.enabled = s.effects = s.music = true;
  s.unlock();
  window.setInterval = real;
  if (job.steps) {
    s.ambBus.gain.value = 0;
    s.moodName = job.mood;
    s.placeName = "war";
    s.nextStep = lead;
    s.crackle = s.cricket = () => {};
    running = true;
    const set = s.droneGain.gain;
    s.droneGain = { gain: { setTargetAtTime() {} } };
    set.value = 0.045;
    s.schedule();
  } else if (job.ambient) {
    s.musicBus.gain.value = 0;
    if (job.ambient === "static") s.staticGain.gain.value = 0.035;
    if (job.ambient === "night") for (let t = 0.3; t < sec - 0.3; t += 0.5 + Math.random() * 2) s.cricket(t);
    if (job.ambient === "stove") { s.windLevel.gain.value = 0.3; for (let t = 0.1; t < sec - 0.2; t += 0.1 + Math.random() * 0.8) s.crackle(t); }
  } else {
    s.ambBus.gain.value = 0;
    s.musicBus.gain.value = 0;
    s[`s_${job.name}`](job.o, 0.005);
  }
  const data = (await ctx.startRendering()).getChannelData(0);
  let cut = data;
  if (job.steps || job.ambient) {
    const L = Math.round((job.steps ? loop : job.sec) * rate);
    const from = Math.round(lead * rate) + L;
    cut = data.slice(from, from + L);
    const x = Math.round(0.4 * rate);
    for (let i = 0; i < x; i++) {
      const k = i / x;
      cut[L - x + i] = cut[L - x + i] * Math.cos((k * Math.PI) / 2) + data[from - x + i] * Math.sin((k * Math.PI) / 2);
    }
  } else {
    let end = cut.length;
    while (end > 2000 && Math.abs(cut[end - 1]) < 0.0015) end--;
    cut = cut.slice(0, end);
    const x = Math.min(1500, end);
    for (let i = 0; i < x; i++) cut[end - 1 - i] *= i / x;
  }
  let peak = 0;
  const pcm = new Int16Array(cut.length);
  for (let i = 0; i < cut.length; i++) { peak = Math.max(peak, Math.abs(cut[i])); pcm[i] = Math.max(-1, Math.min(1, cut[i])) * 32767; }
  const bytes = new Uint8Array(pcm.buffer);
  let str = "";
  for (let i = 0; i < bytes.length; i += 32768) str += String.fromCharCode(...bytes.subarray(i, i + 32768));
  return { peak, pcm: btoa(str) };
}, job);

const all = [
  ...jobs,
  ...loops.map(([file, mood, bpm, steps]) => ({ file, mood, bpm, steps })),
  { file: "amb_night", ambient: "night", sec: 14 },
  { file: "amb_stove", ambient: "stove", sec: 9 },
  { file: "amb_static", ambient: "static", sec: 7 },
];
for (const job of all) {
  const { pcm, peak } = await render(job);
  if (peak < 0.003) console.log("quiet:", job.file, peak);
  const raw = join(tmpdir(), `${job.file}.pcm`);
  writeFileSync(raw, Buffer.from(pcm, "base64"));
  execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-f", "s16le", "-ar", "44100", "-ac", "1", "-i", raw, "-c:a", "libvorbis", "-q:a", "3", join(out, `${job.file}.ogg`)]);
  rmSync(raw);
}
await page.context().browser().close();
console.log(`${all.length} sounds`);

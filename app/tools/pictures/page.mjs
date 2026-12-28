// The few browser things the web scene expects, for running it in Node.
import { createCanvas } from "@napi-rs/canvas";

let seed = 20261228;
Math.random = () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
export const reseed = (n) => (seed = n);

const noop = () => {};
globalThis.innerWidth = 720;
globalThis.innerHeight = 1600;
globalThis.devicePixelRatio = 1;
globalThis.self = globalThis;
globalThis.window = globalThis;
globalThis.matchMedia = () => ({ matches: false, addEventListener: noop });
globalThis.location = { search: "", href: "http://localhost/" };
globalThis.addEventListener ??= noop;
globalThis.requestAnimationFrame ??= (f) => setTimeout(() => f(performance.now()), 16);
globalThis.cancelAnimationFrame ??= clearTimeout;
globalThis.ProgressEvent ??= class ProgressEvent extends Event {};
globalThis.document = {
  createElement: (tag) => {
    if (tag !== "canvas") return { style: {}, classList: { add: noop }, append: noop };
    return createCanvas(1, 1);
  },
  createElementNS: (_, tag) => globalThis.document.createElement(tag),
  addEventListener: noop,
  body: { append: noop },
};

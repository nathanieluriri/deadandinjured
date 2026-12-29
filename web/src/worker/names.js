// Whole words only, so that Scunthorpe and grape stay welcome.
const WORDS = new Set(["rape", "rapist", "shit", "cunt", "cock", "dick", "slut", "whore", "nazi", "kkk", "porn", "sex", "anal", "penis", "vagina"]);
// Never part of an innocent name, in ROT13.
const PARTS = ["shpx", "avttre", "avttn", "snttbg", "uvgyre", "cnrqb", "crqbcuvy", "ovgpu", "xvxr", "jrgonpx"].map((w) =>
  w.replace(/[a-z]/g, (c) => String.fromCharCode(((c.charCodeAt(0) - 84) % 26) + 97)),
);
const LEET = { 0: "o", 1: "i", 3: "e", 4: "a", 5: "s", 7: "t" };

export function rude(name) {
  const plain = String(name).toLowerCase().replace(/[013457]/g, (c) => LEET[c]);
  const run = plain.replace(/[^a-z]/g, "");
  return plain.split(/[^a-z]+/).some((w) => WORDS.has(w)) || WORDS.has(run) || PARTS.some((w) => run.includes(w));
}

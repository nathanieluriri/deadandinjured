import test from "node:test";
import assert from "node:assert/strict";
import { verifyIdToken, wellKnown } from "../src/worker/app.js";
import { rude } from "../src/worker/names.js";

const b64 = (x) => Buffer.from(typeof x === "string" ? x : JSON.stringify(x)).toString("base64url");
const RSA = { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]) };
const pair = await crypto.subtle.generateKey(RSA, true, ["sign", "verify"]);
const other = await crypto.subtle.generateKey(RSA, true, ["sign", "verify"]);
const jwk = { ...(await crypto.subtle.exportKey("jwk", pair.publicKey)), kid: "k1" };
const fetcher = async () => new Response(JSON.stringify({ keys: [jwk] }));
const now = 1_800_000_000_000;
const env = { GOOGLE_CLIENT_ID: "web", GOOGLE_APP_CLIENT_IDS: "ios, android", APPLE_CLIENT_IDS: "com.uririnathaniel.deadandinjured" };
const claims = { iss: "https://accounts.google.com", aud: "ios", sub: "42", exp: now / 1000 + 60 };

async function token(over = {}, { head = { alg: "RS256", kid: "k1" }, key = pair.privateKey } = {}) {
  const text = `${b64(head)}.${b64({ ...claims, ...over })}`;
  return `${text}.${Buffer.from(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, Buffer.from(text))).toString("base64url")}`;
}
const check = (t, provider = "google") => verifyIdToken(t, provider, env, { fetcher, now });

test("a good Google or Apple token names its account", async () => {
  assert.equal(await check(await token()), "42");
  assert.equal(await check(await token({ aud: "web" })), "42");
  assert.equal(await check(await token({ iss: "https://appleid.apple.com", aud: "com.uririnathaniel.deadandinjured" }), "apple"), "42");
});

test("a bad token is refused", async () => {
  const good = await token();
  const [h, , s] = good.split(".");
  assert.equal(await check(`${h}.${b64({ ...claims, sub: "43" })}.${s}`), null, "changed claims");
  assert.equal(await check(await token({}, { key: other.privateKey })), null, "someone else's key");
  assert.equal(await check(await token({ aud: "another app" })), null, "another app's token");
  assert.equal(await check(await token({ iss: "https://evil.example" })), null, "another issuer");
  assert.equal(await check(await token({ exp: now / 1000 - 1 })), null, "expired");
  assert.equal(await check(await token({}, { head: { alg: "none", kid: "k1" } })), null, "no algorithm");
  assert.equal(await check(await token({}, { head: { alg: "RS256", kid: "k2" } })), null, "unknown key");
  assert.equal(await check(good, "apple"), null, "wrong provider");
  for (const junk of ["", "a.b.c", null, "x"]) assert.equal(await check(junk), null);
});

test("rude callsigns are turned away and innocent ones are not", () => {
  for (const n of ["Sh1t", "F u c k", "big hitler", "FUCKER"]) assert.ok(rude(n), n);
  for (const n of ["Scunthorpe", "Grape", "Takeshita", "Dickens", "Sergeant 7", "Essex Lad", "Cassandra"]) assert.ok(!rude(n), n);
});

test("link files stay off until they are set up", async () => {
  assert.equal(wellKnown({}, "/.well-known/assetlinks.json"), null);
  assert.equal(wellKnown({}, "/.well-known/apple-app-site-association"), null);
  const r = await wellKnown({ APPLE_TEAM_ID: "TEAM" }, "/.well-known/apple-app-site-association").json();
  assert.match(r.applinks.details[0].appIDs[0], /^TEAM\./);
});

import { currentPlayer, enlist } from "./auth.js";
import { cleanName } from "../shared/rules.js";

const PROVIDERS = {
  google: {
    keys: "https://www.googleapis.com/oauth2/v3/certs",
    issuers: ["https://accounts.google.com", "accounts.google.com"],
    audiences: (env) => [env.GOOGLE_CLIENT_ID, ...list(env.GOOGLE_APP_CLIENT_IDS)],
  },
  apple: {
    keys: "https://appleid.apple.com/auth/keys",
    issuers: ["https://appleid.apple.com"],
    audiences: (env) => list(env.APPLE_CLIENT_IDS),
  },
};
const list = (s) => String(s || "").split(",").map((x) => x.trim()).filter(Boolean);
const unb64 = (s) => Uint8Array.from(atob(String(s).replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));
const parse = (s) => JSON.parse(new TextDecoder().decode(unb64(s)));

// Checks an ID token that an app got from Google or Apple. Unlike the website's flow this one comes
// from the player's own device, so its signature must be checked. Returns the account's id or null.
export async function verifyIdToken(token, provider, env, { fetcher = fetch, now = Date.now() } = {}) {
  const p = PROVIDERS[provider];
  const parts = String(token || "").split(".");
  if (!p || parts.length !== 3) return null;
  let head, claims, signature;
  try {
    head = parse(parts[0]);
    claims = parse(parts[1]);
    signature = unb64(parts[2]);
  } catch {
    return null;
  }
  const audiences = p.audiences(env).filter(Boolean);
  if (head.alg !== "RS256" || !p.issuers.includes(claims.iss) || !audiences.includes(claims.aud)) return null;
  if (!(claims.exp * 1000 > now) || typeof claims.sub !== "string" || !claims.sub) return null;
  const r = await fetcher(p.keys, { cf: { cacheTtl: 3600, cacheEverything: true } });
  if (!r.ok) return null;
  const jwk = (await r.json()).keys?.find((k) => k.kid === head.kid && k.kty === "RSA");
  if (!jwk) return null;
  const algorithm = { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" };
  const key = await crypto.subtle.importKey("jwk", { kty: "RSA", n: jwk.n, e: jwk.e }, algorithm, false, ["verify"]);
  const good = await crypto.subtle.verify(algorithm.name, key, signature, new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  return good ? claims.sub : null;
}

export async function crowded(req, env, path) {
  if (!env.LIMIT || req.method !== "POST" || !/^\/api\/(login|enlist|report|auth\/)/.test(path)) return false;
  const { success } = await env.LIMIT.limit({ key: `${path}:${req.headers.get("CF-Connecting-IP") || "local"}` });
  return !success;
}

export async function blockedBy(env, id) {
  try {
    const { results } = await env.DB.prepare("SELECT blocked FROM blocks WHERE player = ?1 LIMIT 50").bind(id).all();
    return results.map((r) => r.blocked);
  } catch {
    return [];
  }
}

export async function appRoute(req, env, path, { json, body, enter }) {
  if (path === "/api/app" && req.method === "GET") {
    return json({
      oldest: Number(env.APP_OLDEST || 1),
      google: !!env.GOOGLE_CLIENT_ID,
      apple: list(env.APPLE_CLIENT_IDS).length > 0,
      notice: String(env.APP_NOTICE || ""),
    }, 200, { "Cache-Control": "public, max-age=300" });
  }

  const provider = path.match(/^\/api\/auth\/(google|apple)\/token$/)?.[1];
  if (provider && req.method === "POST") {
    const b = await body(req);
    const sub = await verifyIdToken(b.token, provider, env);
    if (!sub) return json({ error: "That sign-in could not be checked" }, 401);
    // `provider` is one of the two names in the pattern above, never anything a client typed.
    const owner = await env.DB.prepare(`SELECT id FROM players WHERE ${provider} = ?1`).bind(sub).first();
    const me = await currentPlayer(req, env);
    if (owner && me && owner.id !== me.id) return json({ error: "That account belongs to another soldier" }, 409);
    if (owner) return enter(owner.id, 200);
    let id = me?.id;
    if (!id) {
      if (!b.name) return json({ fresh: true });
      const r = await enlist(env, b.name);
      if (r.error) return json({ error: r.error }, 409);
      id = r.id;
    }
    const r = await env.DB.prepare(`UPDATE players SET ${provider} = ?1 WHERE id = ?2 AND ${provider} IS NULL`).bind(sub, id).run();
    if (!r.meta.changes) return json({ error: "This soldier already has another account linked" }, 409);
    return enter(id, me ? 200 : 201);
  }

  if (path === "/api/account/delete" && req.method === "POST") {
    const me = await currentPlayer(req, env);
    if (!me) return json({ error: "Sign in first" }, 401);
    if (cleanName((await body(req)).name).toLowerCase() !== me.name_key) return json({ error: "Type your callsign to delete it" }, 400);
    await env.DB.batch([
      env.DB.prepare("DELETE FROM sessions WHERE player_id = ?1").bind(me.id),
      env.DB.prepare("DELETE FROM iqly_events WHERE player_id = ?1").bind(me.id),
      env.DB.prepare("DELETE FROM players WHERE id = ?1").bind(me.id),
    ]);
    await env.DB.prepare("DELETE FROM blocks WHERE player = ?1 OR blocked = ?1").bind(me.id).run().catch(() => {});
    return json({ ok: true });
  }

  if ((path === "/api/report" || path === "/api/block") && req.method === "POST") {
    const me = await currentPlayer(req, env);
    if (!me) return json({ error: "Sign in first" }, 401);
    const b = await body(req);
    const them = await env.DB.prepare("SELECT id FROM players WHERE name_key = ?1").bind(cleanName(b.name).toLowerCase()).first();
    if (!them || them.id === me.id) return json({ error: "No such soldier" }, 404);
    const now = Date.now();
    const block = env.DB.prepare("INSERT OR IGNORE INTO blocks (player, blocked, created_at) VALUES (?1, ?2, ?3)").bind(me.id, them.id, now);
    if (path === "/api/block") await block.run();
    else {
      const reason = String(b.reason || "").slice(0, 300);
      const room = String(b.room || "").slice(0, 8);
      await env.DB.batch([
        block,
        env.DB.prepare("INSERT INTO reports (player, about, room, reason, created_at) VALUES (?1, ?2, ?3, ?4, ?5)").bind(me.id, them.id, room, reason, now),
      ]);
    }
    return json({ ok: true });
  }
  return null;
}

const APP = "com.uririnathaniel.deadandinjured";

// Lets the phone open invite links in the app. Both stay off until the owner sets the values.
export function wellKnown(env, path) {
  const send = (data) => new Response(JSON.stringify(data), { headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" } });
  const certs = list(env.ANDROID_CERTS);
  if (path === "/.well-known/assetlinks.json" && certs.length) {
    return send([{
      relation: ["delegate_permission/common.handle_all_urls"],
      target: { namespace: "android_app", package_name: env.ANDROID_APP_ID || APP, sha256_cert_fingerprints: certs },
    }]);
  }
  if (path === "/.well-known/apple-app-site-association" && env.APPLE_TEAM_ID) {
    return send({ applinks: { details: [{ appIDs: [`${env.APPLE_TEAM_ID}.${env.IOS_APP_ID || APP}`], components: [{ "/": "/r/*" }] }] } });
  }
  return null;
}

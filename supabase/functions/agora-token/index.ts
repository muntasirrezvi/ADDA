// POST { kind: "room", id: 201 }  or  { kind: "call", id: "<call uuid>" }   (+ refresh: true after a seat change)
// Returns a voice token for the signed-in user: Agora (default) or LiveKit, as set by the admin switch
// (app_settings.voice_provider / voice_livekit_rooms). The answer says which: { provider: "agora" | "livekit" }.
// Rooms: users on a seat get a speaker token, everyone else a listener token.
//        The app asks again after taking or leaving a seat and calls renewToken().
// Calls: only the caller and callee, while the call is ringing or active.
//
// Kept small on purpose so it starts fast (no npm packages): one database call (agora_access, which
// also checks the user's login through PostgREST) and the token built with Web Crypto.
// Before: 2-6 s per token (cold start of npm packages + 4 queries); a call stayed silent that long.

const TTL = 86400; // 24 hours, the longest Agora allows; the app renews before it runs out

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

// ---- Agora AccessToken2 ("007"), RTC service only; checked byte-for-byte against agora-token@2.0.7 ----
const enc = new TextEncoder();
class Buf {
  parts: Uint8Array[] = [];
  u16(v: number) { const b = new Uint8Array(2); new DataView(b.buffer).setUint16(0, v, true); this.parts.push(b); return this; }
  u32(v: number) { const b = new Uint8Array(4); new DataView(b.buffer).setUint32(0, v >>> 0, true); this.parts.push(b); return this; }
  bytes(a: Uint8Array) { this.u16(a.length); this.parts.push(a); return this; }
  str(s: string) { return this.bytes(enc.encode(s)); }
  raw(a: Uint8Array) { this.parts.push(a); return this; }
  pack() {
    const out = new Uint8Array(this.parts.reduce((n, p) => n + p.length, 0));
    let i = 0;
    for (const p of this.parts) { out.set(p, i); i += p.length; }
    return out;
  }
}
async function hmac(key: Uint8Array, msg: Uint8Array) {
  const k = await crypto.subtle.importKey("raw", key as BufferSource, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, msg as BufferSource));
}
async function deflate(data: Uint8Array) {
  const cs = new CompressionStream("deflate");
  const w = cs.writable.getWriter();
  w.write(data as BufferSource);
  w.close();
  return new Uint8Array(await new Response(cs.readable).arrayBuffer());
}
function b64(a: Uint8Array) {
  let s = "";
  for (const x of a) s += String.fromCharCode(x);
  return btoa(s);
}
async function rtcToken(appId: string, cert: string, channel: string, uid: number, publisher: boolean, expire: number) {
  const issueTs = Math.floor(Date.now() / 1000);
  const salt = Math.floor(Math.random() * 99999999) + 1;
  const privs = publisher ? [1, 2, 3, 4] : [1]; // join, publish audio, video, data
  const svc = new Buf().u16(1).u16(privs.length);
  for (const p of privs) svc.u16(p).u32(expire);
  svc.str(channel).str(uid === 0 ? "" : String(uid));
  const info = new Buf().str(appId).u32(issueTs).u32(expire).u32(salt).u16(1).raw(svc.pack()).pack();
  let signing = await hmac(new Buf().u32(issueTs).pack(), enc.encode(cert));
  signing = await hmac(new Buf().u32(salt).pack(), signing);
  const sig = await hmac(signing, info);
  return "007" + b64(await deflate(new Buf().bytes(sig).raw(info).pack()));
}

// ---- LiveKit access token (JWT, HS256) ----
const b64url = (a: Uint8Array) => b64(a).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
async function jwt(secret: string, claims: Record<string, unknown>) {
  const head = b64url(enc.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })));
  const body = b64url(enc.encode(JSON.stringify(claims)));
  const sig = await hmac(enc.encode(secret), enc.encode(`${head}.${body}`));
  return `${head}.${body}.${b64url(sig)}`;
}
function lkSources(publisher: boolean, video: boolean) {
  return publisher ? (video ? ["microphone", "camera"] : ["microphone"]) : [];
}
async function livekitToken(key: string, secret: string, room: string, identity: string, publisher: boolean, video: boolean) {
  const now = Math.floor(Date.now() / 1000);
  return await jwt(secret, {
    iss: key, sub: identity, nbf: now - 10, exp: now + TTL,
    video: {
      room, roomJoin: true, canSubscribe: true, canPublishData: false,
      canPublish: publisher, canPublishSources: lkSources(publisher, video),
    },
  });
}
// After taking or leaving a seat: change what this person may do while they stay connected.
async function livekitSetPublisher(url: string, key: string, secret: string, room: string, identity: string, publisher: boolean) {
  const now = Math.floor(Date.now() / 1000);
  const admin = await jwt(secret, { iss: key, nbf: now - 10, exp: now + 60, video: { room, roomAdmin: true } });
  const http = url.replace(/^wss:/, "https:").replace(/^ws:/, "http:").replace(/\/$/, "");
  const r = await fetch(`${http}/twirp/livekit.RoomService/UpdateParticipant`, {
    method: "POST",
    headers: { Authorization: `Bearer ${admin}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      room, identity,
      permission: {
        can_subscribe: true, can_publish: publisher, can_publish_data: false,
        can_publish_sources: publisher ? ["MICROPHONE"] : [],
      },
    }),
  });
  if (!r.ok && r.status !== 404) console.error("livekit UpdateParticipant", r.status, await r.text().catch(() => ""));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth) return json({ error: "Sign in first" }, 401);
    const { kind, id, refresh, video } = await req.json().catch(() => ({}));
    const url = Deno.env.get("SUPABASE_URL")!;
    const r = await fetch(`${url}/rest/v1/rpc/agora_access`, {
      method: "POST",
      headers: { apikey: Deno.env.get("SUPABASE_ANON_KEY")!, Authorization: auth, "Content-Type": "application/json" },
      body: JSON.stringify({ p_kind: String(kind ?? ""), p_id: String(id ?? "") }),
    });
    const body = await r.json().catch(() => ({}));
    if (!r.ok) {
      const msg = String(body?.message ?? "Voice is not available right now");
      const code = String(body?.code ?? "");
      const status = r.status === 401 ? 401 : code === "P0403" ? 403 : code === "P0404" ? 404 : code === "P0410" ? 410 : code === "P0400" ? 400 : 503;
      return json({ error: status === 401 ? "Session expired, sign in again" : msg }, status);
    }
    const uid = Number(body.uid);
    if (body.provider === "livekit") {
      const url = Deno.env.get("LIVEKIT_URL"), key = Deno.env.get("LIVEKIT_API_KEY"), secret = Deno.env.get("LIVEKIT_API_SECRET");
      if (!url || !key || !secret) return json({ error: "Voice is not available right now" }, 503);
      const publisher = body.speaker === true;
      if (refresh === true && kind === "room") await livekitSetPublisher(url, key, secret, body.channel, String(uid), publisher);
      return json({
        provider: "livekit",
        url,
        channel: body.channel,
        uid,
        token: await livekitToken(key, secret, body.channel, String(uid), publisher, kind === "call" && video === true),
        role: publisher ? "speaker" : "listener",
        expiresAt: Math.floor(Date.now() / 1000) + TTL,
      });
    }
    const appId = Deno.env.get("AGORA_APP_ID")!, cert = Deno.env.get("AGORA_APP_CERTIFICATE")!;
    const token = await rtcToken(appId, cert, body.channel, uid, body.speaker === true, TTL);
    return json({
      provider: "agora",
      appId,
      channel: body.channel,
      uid,
      token,
      role: body.speaker === true ? "speaker" : "listener",
      expiresAt: Math.floor(Date.now() / 1000) + TTL,
    });
  } catch (e) {
    console.error(e);
    return json({ error: "Voice is not available right now" }, 500);
  }
});

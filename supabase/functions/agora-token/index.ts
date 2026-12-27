// POST { kind: "room", id: 201 }  or  { kind: "call", id: "<call uuid>" }
// Returns a voice token for the signed-in user, for the voice service chosen in the console
// (app_settings.voice_provider: Agora or LiveKit). LiveKit is used only when its three secrets are set.
// { kind: "status" } tells the console whether LiveKit is set up.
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

// ---- LiveKit: an HS256 access token, and a server call to change someone's mic permission ----
const b64url = (a: Uint8Array) => b64(a).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
async function jwt(key: string, secret: string, claims: Record<string, unknown>, ttl: number) {
  const now = Math.floor(Date.now() / 1000);
  const part = (o: unknown) => b64url(enc.encode(JSON.stringify(o)));
  const head = part({ alg: "HS256", typ: "JWT" }) + "." + part({ iss: key, nbf: now - 10, exp: now + ttl, ...claims });
  return head + "." + b64url(await hmac(enc.encode(secret), enc.encode(head)));
}
// The keys come from the function secrets, or else from Supabase Vault (read with the service role).
type LiveKit = { url: string; key: string; secret: string };
let fromVault: { at: number; lk: LiveKit | null } | null = null;
async function livekit(): Promise<LiveKit | null> {
  const url = Deno.env.get("LIVEKIT_URL") ?? "", key = Deno.env.get("LIVEKIT_API_KEY") ?? "", secret = Deno.env.get("LIVEKIT_API_SECRET") ?? "";
  if (url && key && secret) return { url, key, secret };
  if (fromVault && Date.now() - fromVault.at < 60_000) return fromVault.lk;
  try {
    const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/rest/v1/rpc/livekit_keys`, {
      method: "POST",
      headers: { apikey: service, Authorization: `Bearer ${service}`, "Content-Type": "application/json" },
      body: "{}",
    });
    if (!r.ok) throw new Error(`livekit_keys ${r.status}`);
    const v = await r.json();
    const lk = v.livekit_url && v.livekit_api_key && v.livekit_api_secret ? { url: v.livekit_url, key: v.livekit_api_key, secret: v.livekit_api_secret } : null;
    fromVault = { at: Date.now(), lk };
    return lk;
  } catch (e) {
    console.error(e);
    return null;
  }
}
/** Someone already connected took or left a seat: tell LiveKit, so no reconnect is needed. */
async function setPermission(lk: { url: string; key: string; secret: string }, room: string, identity: string, speaker: boolean) {
  try {
    const admin = await jwt(lk.key, lk.secret, { video: { roomAdmin: true, room } }, 60);
    await fetch(`${lk.url.replace(/^ws/, "http").replace(/\/$/, "")}/twirp/livekit.RoomService/UpdateParticipant`, {
      method: "POST",
      headers: { Authorization: `Bearer ${admin}`, "Content-Type": "application/json" },
      body: JSON.stringify({ room, identity, permission: { can_subscribe: true, can_publish: speaker, can_publish_data: false } }),
      signal: AbortSignal.timeout(4000),
    });
  } catch (e) {
    console.error("livekit permission", e);
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    if (!auth) return json({ error: "Sign in first" }, 401);
    const { kind, id, lk: knowsLiveKit, refresh } = await req.json().catch(() => ({}));
    if (kind === "status") return json({ livekit: (await livekit()) !== null });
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
    const wanted = body.provider === "livekit" ? "livekit" : "agora";
    const lk = wanted === "livekit" ? await livekit() : null;
    if (lk) {
      // an old app only speaks Agora: it would sit alone in a silent room, so ask for the update instead
      if (knowsLiveKit !== true) return json({ error: "Voice is not available in this version. Please update Adda." }, 426);
      const uid = Number(body.uid), speaker = body.speaker === true;
      const token = await jwt(lk.key, lk.secret, {
        sub: String(uid),
        video: { room: body.channel, roomJoin: true, canSubscribe: true, canPublish: speaker, canPublishData: false },
      }, TTL);
      if (refresh === true) await setPermission(lk, body.channel, String(uid), speaker);
      return json({ provider: "livekit", wanted, url: lk.url, channel: body.channel, uid, token, role: speaker ? "speaker" : "listener", expiresAt: Math.floor(Date.now() / 1000) + TTL });
    }
    const appId = Deno.env.get("AGORA_APP_ID")!, cert = Deno.env.get("AGORA_APP_CERTIFICATE")!;
    const uid = Number(body.uid);
    const token = await rtcToken(appId, cert, body.channel, uid, body.speaker === true, TTL);
    return json({
      provider: "agora",
      wanted,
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

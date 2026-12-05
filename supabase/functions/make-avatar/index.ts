// Two ways to make an AI avatar, both free:
//  - photo:   POST { image: "<base64>", style }  → turns the user's photo into a stylised avatar with FLUX.2 [klein].
//             Runs on Pollinations (secret POLLINATIONS_TOKEN, a free key from enter.pollinations.ai) or on
//             Cloudflare Workers AI (secrets CF_ACCOUNT_ID, CF_API_TOKEN; free daily allowance). Either one is enough;
//             with both, Cloudflare is tried first and Pollinations takes over if it fails.
//  - design:  POST { mode: "design", traits: {...}, style } → draws an avatar from the look the user picks
//             (gender, skin, hair, outfit …): Cloudflare FLUX.1 [schnell] (free daily allowance) when set up,
//             else Pollinations' free model (no credits; small logo; 1 image every 45 s per server).
//  - check:   POST { check: true } → { photo: bool, design: true }
// Credits: "Design me" only uses free allowances. "From my photo" uses paid credits, so it has its own
// daily limit (ai_photo_daily_limit, default 1; ai_photo_daily_limit_vip for active VIPs, default 3; Bangladesh days).
// The result is stored in the avatars bucket and its public URL returned.
import { adminClient, env, HttpError, json, requireUser, serve } from "../_shared/util.ts";

const MODEL = "@cf/black-forest-labs/flux-2-klein-4b";

const KEEP = "Keep the same person: same face shape, eyes, nose, hairstyle, hair colour, skin tone, facial hair, glasses and expression.";
const STYLES: Record<string, string> = {
  "3d":
    `Turn the person in image 0 into a fancy 3D animated movie character portrait. ${KEEP} Glossy realistic 3D render with a playful cartoon vibe, big expressive eyes, soft subsurface skin, detailed hair strands, cinematic rim lighting, smooth colourful gradient background, head and shoulders, centered, high detail.`,
  anime:
    `Turn the person in image 0 into a beautiful modern anime character portrait. ${KEEP} Clean line art, rich cel shading, sparkling eyes, vibrant colours, soft glowing background, head and shoulders, centered, high detail.`,
  comic:
    `Turn the person in image 0 into a bold comic book hero portrait. ${KEEP} Realistic proportions with a cartoon vibe, strong ink outlines, halftone shading, punchy colours, dynamic light, head and shoulders, centered.`,
  royal:
    `Turn the person in image 0 into a regal fantasy portrait with a cartoon vibe. ${KEEP} Elegant gold-trimmed outfit, warm candle lighting, painterly yet realistic 3D style, luxurious dark background with golden bokeh, head and shoulders, centered.`,
};

function b64ToBytes(b64: string): Uint8Array {
  const clean = b64.replace(/^data:[^;]+;base64,/, "");
  const bin = atob(clean);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

const LOOK: Record<string, string> = {
  "3d":
    "fancy 3D animated movie character portrait, glossy realistic 3D render with a playful cartoon vibe, big expressive eyes, soft subsurface skin, detailed hair strands, cinematic rim lighting, smooth colourful gradient background",
  anime: "beautiful modern anime character portrait, clean line art, rich cel shading, sparkling eyes, vibrant colours, soft glowing background",
  comic: "bold comic book hero portrait, strong ink outlines, halftone shading, punchy colours, dynamic light",
  royal:
    "regal fantasy portrait with a cartoon vibe, elegant gold-trimmed outfit, warm candle lighting, painterly yet realistic 3D style, luxurious dark background with golden bokeh",
};

const pick = (v: unknown, allowed: string[], d: string) => (typeof v === "string" && allowed.includes(v) ? v : d);

function designPrompt(t: Record<string, unknown>, style: string): string {
  const who = pick(t.gender, ["young man", "young woman", "boy", "girl", "man", "woman"], "young man");
  const skin = pick(t.skin, ["fair", "light brown", "brown", "dark brown", "deep dark"], "light brown");
  const hair = pick(t.hair, ["short", "long straight", "long wavy", "curly", "buzz cut", "bun", "ponytail", "hijab", "bald"], "short");
  const colour = pick(t.hairColor, ["black", "dark brown", "brown", "blonde", "red", "silver", "blue", "pink"], "black");
  const outfit = pick(t.outfit, ["hoodie", "suit and tie", "panjabi", "saree", "t-shirt", "leather jacket", "sherwani", "kurti", "abaya"], "hoodie");
  const extra = pick(t.extra, ["none", "glasses", "sunglasses", "beard", "headphones", "cap", "earrings", "crown"], "none");
  const mood = pick(t.mood, ["smiling", "confident", "cool", "cute", "serious"], "smiling");
  const hairText = hair === "hijab" ? `wearing a ${colour === "black" ? "black" : "pastel"} hijab` : hair === "bald" ? "bald head" : `${hair} ${colour} hair`;
  return `${LOOK[style] ?? LOOK["3d"]}. A ${mood} South Asian ${who} with ${skin} skin, ${hairText}, wearing a ${outfit}${
    extra !== "none" ? `, with ${extra}` : ""
  }. Head and shoulders, centered, looking at the viewer, high detail, no text, no watermark.`;
}

async function pollinations(prompt: string, imageUrl?: string, free = false): Promise<Uint8Array> {
  const token = free ? undefined : env("POLLINATIONS_TOKEN", false);
  const seed = Math.floor(Math.random() * 1_000_000);
  // with a key: FLUX.2 [klein] (also edits a photo); without: the free classic model
  const q = `width=768&height=768&model=${token ? "klein" : "flux"}&nologo=true&private=true&safe=true&seed=${seed}` +
    (imageUrl ? `&image=${encodeURIComponent(imageUrl)}` : "");
  const url = token
    ? `https://gen.pollinations.ai/image/${encodeURIComponent(prompt)}?${q}`
    : `https://image.pollinations.ai/prompt/${encodeURIComponent(prompt)}?${q}`;
  for (let attempt = 0; attempt < 3; attempt++) {
    const res = await fetch(url, { headers: token ? { Authorization: `Bearer ${token}` } : {} });
    if (res.ok && (res.headers.get("content-type") ?? "").startsWith("image/")) return new Uint8Array(await res.arrayBuffer());
    console.error("pollinations", res.status, (await res.text().catch(() => "")).slice(0, 200));
    if (res.status !== 429 && res.status < 500) break;
    await new Promise((r) => setTimeout(r, 16000));
  }
  throw new HttpError(503, "The avatar studio is busy right now. Please try again in a minute.");
}

// FLUX.2 [klein] on Cloudflare Workers AI (free daily allowance)
async function cloudflare(prompt: string, image: string): Promise<Uint8Array> {
  const account = env("CF_ACCOUNT_ID", false);
  const token = env("CF_API_TOKEN", false);
  const form = new FormData();
  form.append("prompt", prompt);
  form.append("input_image_0", new Blob([b64ToBytes(image) as BlobPart], { type: "image/jpeg" }), "photo.jpg");
  form.append("width", "768");
  form.append("height", "768");
  const res = await fetch(`https://api.cloudflare.com/client/v4/accounts/${account}/ai/run/${MODEL}`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}` },
    body: form,
  });
  const body = await res.json().catch(() => null) as { success?: boolean; result?: { image?: string }; errors?: { message?: string }[] } | null;
  const out = body?.result?.image;
  if (!res.ok || !out) {
    console.error("cloudflare", res.status, JSON.stringify(body?.errors ?? body));
    throw new HttpError(res.status === 429 ? 429 : 503, "cloudflare unavailable");
  }
  return b64ToBytes(out);
}

// FLUX.1 [schnell] text-to-image on Cloudflare Workers AI (free daily allowance), for "Design me"
async function cloudflareDraw(prompt: string): Promise<Uint8Array> {
  const account = env("CF_ACCOUNT_ID", false);
  const token = env("CF_API_TOKEN", false);
  const res = await fetch(`https://api.cloudflare.com/client/v4/accounts/${account}/ai/run/@cf/black-forest-labs/flux-1-schnell`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ prompt: `${prompt} (variation ${Math.floor(Math.random() * 1_000_000)})`, steps: 6 }), // schnell takes no seed
  });
  const body = await res.json().catch(() => null) as { result?: { image?: string }; errors?: unknown } | null;
  const out = body?.result?.image;
  if (!res.ok || !out) {
    console.error("cloudflare draw", res.status, JSON.stringify(body?.errors ?? body));
    throw new HttpError(503, "cloudflare unavailable");
  }
  return b64ToBytes(out);
}

// Pollinations reads the photo from a link: put it in the user's own folder for a moment
// deno-lint-ignore no-explicit-any
async function pollinationsPhoto(db: any, uid: string, prompt: string, image: string): Promise<Uint8Array> {
  const src = `${uid}/src-${Date.now()}.jpg`;
  const up0 = await db.storage.from("avatars").upload(src, b64ToBytes(image), { contentType: "image/jpeg", upsert: false });
  if (up0.error) throw new Error(up0.error.message);
  try {
    return await pollinations(prompt, db.storage.from("avatars").getPublicUrl(src).data.publicUrl);
  } finally {
    await db.storage.from("avatars").remove([src]);
  }
}

serve(async (req) => {
  const user = await requireUser(req);
  const body0 = await req.json().catch(() => ({}));
  const { image, style = "3d", mode = "photo", traits = {} } = body0;
  const cfReady = !!(env("CF_ACCOUNT_ID", false) && env("CF_API_TOKEN", false));
  const polReady = !!env("POLLINATIONS_TOKEN", false);
  if (body0.check) return json({ photo: cfReady || polReady, design: true });
  const design = mode === "design";
  if (!design) {
    if (typeof image !== "string" || image.length < 100) throw new HttpError(400, "Choose a photo first");
    if (image.length > 1_500_000) throw new HttpError(413, "Photo is too large");
  }
  const prompt = STYLES[style];
  if (!prompt) throw new HttpError(400, "Unknown style");

  const db = adminClient();
  const { data: me } = await db.from("profiles").select("banned_until, deleted_at, vip_until, vip_level").eq("id", user.id).single();
  if (!me || me.deleted_at || (me.banned_until && new Date(me.banned_until) > new Date())) throw new HttpError(403, "Account restricted");

  const { data: settings } = await db.from("app_settings").select("key, value")
    .in("key", ["ai_avatar_enabled", "ai_avatar_daily_limit", "ai_photo_daily_limit", "ai_photo_daily_limit_vip"]);
  const s = Object.fromEntries((settings ?? []).map((r) => [r.key, r.value]));
  if (s.ai_avatar_enabled === false) throw new HttpError(403, "AI avatars are switched off right now");
  const vip = !!(me.vip_until && new Date(me.vip_until) > new Date() && Number(me.vip_level ?? 0) > 0);
  const limit = design ? Number(s.ai_avatar_daily_limit ?? 3) : vip ? Number(s.ai_photo_daily_limit_vip ?? 3) : Number(s.ai_photo_daily_limit ?? 1);
  // start of today in Bangladesh (UTC+6)
  const dhaka = new Date(Date.now() + 6 * 3600_000);
  dhaka.setUTCHours(0, 0, 0, 0);
  const since = new Date(dhaka.getTime() - 6 * 3600_000);
  let cq = db.from("ai_avatars").select("id", { count: "exact", head: true }).eq("user_id", user.id).gte("created_at", since.toISOString());
  cq = design ? cq.like("style", "design-%") : cq.not("style", "like", "design-%");
  const { count } = await cq;
  if ((count ?? 0) >= limit) {
    throw new HttpError(429, design
      ? `You can design ${limit} avatars a day. Try again tomorrow.`
      : `You can make ${limit} photo avatar${limit === 1 ? "" : "s"} a day${vip ? "" : " (VIPs get more)"}. Try again tomorrow, or use Design me.`);
  }

  let bytes: Uint8Array;
  if (design) {
    // free first: Cloudflare's daily allowance (no logo), then Pollinations' free model (1 image / 45 s per server, small logo)
    const dp = designPrompt(traits ?? {}, style);
    let got: Uint8Array | null = null;
    if (cfReady) {
      try {
        got = await cloudflareDraw(dp);
      } catch (e) {
        console.error("cloudflare design failed, trying pollinations", e instanceof Error ? e.message : e);
      }
    }
    bytes = got ?? await pollinations(dp, undefined, true);
  } else {
    if (!cfReady && !polReady) throw new HttpError(503, "Photo avatars are not switched on yet — use Design instead");
    // Cloudflare first (free daily allowance), Pollinations if Cloudflare fails or isn't set up
    let lastErr: unknown = null;
    let got: Uint8Array | null = null;
    if (cfReady) {
      try {
        got = await cloudflare(prompt, image);
      } catch (e) {
        lastErr = e;
        console.error("cloudflare failed, trying pollinations", e instanceof Error ? e.message : e);
      }
    }
    if (!got && polReady) {
      try {
        got = await pollinationsPhoto(db, user.id, prompt, image);
      } catch (e) {
        lastErr = e;
      }
    }
    if (!got) {
      throw new HttpError(503, "The avatar studio is busy right now. Please try again later, or use Design me.");
    }
    bytes = got;
  }
  const isPng = bytes[0] === 0x89 && bytes[1] === 0x50;
  const path = `${user.id}/ai-${Date.now()}.${isPng ? "png" : "jpg"}`;
  const up = await db.storage.from("avatars").upload(path, bytes, { contentType: isPng ? "image/png" : "image/jpeg", upsert: false });
  if (up.error) throw new Error(up.error.message);
  const url = db.storage.from("avatars").getPublicUrl(path).data.publicUrl;
  await db.from("ai_avatars").insert({ user_id: user.id, image_url: url, style: design ? `design-${style}` : style });
  return json({ url, left: Math.max(0, limit - (count ?? 0) - 1) });
});

// Art studio worker: draws queued store/gift art (public.art_jobs) with Cloudflare Workers AI and saves it to the
// public "art" bucket. It only works jobs the database owner queued, so calling it needs no login.
import { adminClient, env, json, serve } from "../_shared/util.ts";

const MODELS: Record<string, string> = {
  "flux-schnell": "@cf/black-forest-labs/flux-1-schnell",
  "flux-2-klein": "@cf/black-forest-labs/flux-2-klein-4b",
  "lucid-origin": "@cf/leonardo/lucid-origin",
  "phoenix": "@cf/leonardo/phoenix-1.0",
};

function b64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64.replace(/^data:[^;]+;base64,/, ""));
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

type Job = { id: number; name: string; prompt: string; model: string; width: number; height: number; seed: number };

async function draw(j: Job): Promise<Uint8Array> {
  const model = MODELS[j.model] ?? j.model;
  const url = `https://api.cloudflare.com/client/v4/accounts/${env("CF_ACCOUNT_ID")}/ai/run/${model}`;
  const headers: Record<string, string> = { Authorization: `Bearer ${env("CF_API_TOKEN")}` };
  let body: BodyInit;
  if (model.includes("flux-2")) {
    const f = new FormData();
    f.append("prompt", j.prompt);
    f.append("width", String(j.width));
    f.append("height", String(j.height));
    f.append("seed", String(j.seed));
    body = f;
  } else {
    headers["Content-Type"] = "application/json";
    const p: Record<string, unknown> = { prompt: j.prompt, seed: j.seed };
    if (model.includes("schnell")) p.steps = 8;
    else { p.width = j.width; p.height = j.height; }
    body = JSON.stringify(p);
  }
  const res = await fetch(url, { method: "POST", headers, body });
  const type = res.headers.get("content-type") ?? "";
  if (res.ok && type.startsWith("image/")) return new Uint8Array(await res.arrayBuffer());
  const out = await res.json().catch(() => null) as { result?: { image?: string }; errors?: unknown } | null;
  if (res.ok && out?.result?.image) return b64ToBytes(out.result.image);
  throw new Error(`cloudflare ${res.status}: ${JSON.stringify(out?.errors ?? out).slice(0, 300)}`);
}

serve(async () => {
  const db = adminClient();
  const started = Date.now();
  const done: unknown[] = [];
  while (Date.now() - started < 110_000) {
    const { data: j } = await db.rpc("art_claim");
    if (!j || !j.id) break;
    try {
      const bytes = await draw(j as Job);
      const png = bytes[0] === 0x89 && bytes[1] === 0x50;
      const path = `${j.name}-${j.id}.${png ? "png" : "jpg"}`;
      const up = await db.storage.from("art").upload(path, bytes, { contentType: png ? "image/png" : "image/jpeg", upsert: true });
      if (up.error) throw new Error(up.error.message);
      const url = db.storage.from("art").getPublicUrl(path).data.publicUrl;
      await db.from("art_jobs").update({ status: "done", url, error: null, done_at: new Date().toISOString() }).eq("id", j.id);
      done.push({ id: j.id, url });
    } catch (e) {
      const msg = e instanceof Error ? e.message : String(e);
      console.error("art job", j.id, msg);
      if (msg.includes(" 429")) {
        // daily allowance used up: put the job back without counting the try, and stop for now
        await db.from("art_jobs").update({ status: "queued", tries: Math.max(0, (j.tries ?? 1) - 1), error: msg.slice(0, 500) }).eq("id", j.id);
        break;
      }
      await db.from("art_jobs").update({ status: (j.tries ?? 1) >= 3 ? "failed" : "queued", error: msg.slice(0, 500) }).eq("id", j.id);
    }
  }
  return json({ done });
});

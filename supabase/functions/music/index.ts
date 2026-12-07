// Music for reels, from the free Audius API (open catalogue; Audius' API terms + Open Music License allow apps
// to stream tracks as long as artists are credited — we always show the artist name).
//   POST { tab: "trending" | "pop" | "hiphop" | "lofi" | "romantic" | "chill" | "party" | "world" } → list of tracks
//   POST { q: "text" }                → search
//   POST { use: "<audius id>" }       → saves the track to music_tracks, returns the row
// Left out: tracks the artist has locked (premium / gated), tracks staff switched off (music_tracks.active = false),
// and anything that looks like a re-upload of a label's or film song (label names, famous singers, "official video",
// "(MP3_128K)" ...): only music the uploader made themselves should be offered.
import { adminClient, HttpError, json, requireUser, serve } from "../_shared/util.ts";

const API = "https://api.audius.co/v1";
const APP = "adda";

type T = Record<string, unknown>;

const cache = new Map<string, { at: number; data: T[] }>();

async function get(path: string): Promise<T[]> {
  const hit = cache.get(path);
  if (hit && Date.now() - hit.at < 10 * 60_000) return hit.data;
  const sep = path.includes("?") ? "&" : "?";
  const r = await fetch(`${API}${path}${sep}app_name=${APP}`, { headers: { Accept: "application/json" } });
  if (!r.ok) throw new HttpError(502, `music service ${r.status}`);
  const body = await r.json();
  const data = (Array.isArray(body?.data) ? body.data : body?.data ? [body.data] : []) as T[];
  cache.set(path, { at: Date.now(), data });
  return data;
}

// words that give away a copied label / film / star song (checked in title, tags, file name and uploader)
const COPIED = new RegExp(
  [
    "t[- ]?series", "sony ?music", "zee ?music", "saregama", "tips ?(music|official)", "\\byrf\\b", "eros ?now", "speed ?records",
    "venus ?(music|records)", "g[- ]?series", "laser ?vision", "sangeeta", "cd ?choice", "universal ?music", "warner", "atlantic ?records",
    "official ?(music ?|audio ?|lyric(al)? ?)?video", "full ?(video ?)?song", "lyrical", "lyrics? ?video", "mp3_?\\d", "\\(\\d{2,3}k\\)",
    "\\d{3} ?kbps", "\\bmovie\\b", "\\bfilm\\b", "bollywood ?hits?", "\\bremake\\b", "slowed", "\\breverb\\b", "8d ?audio", "mashup", "remix", "bootleg", "\\bflip\\b", "\\bedit\\)", "\\bcover\\b", "\\(video\\)", "latest ?(hindi|bangla|bengali) ?song", "\\bost\\b",
    "arijit", "atif ?aslam", "shreya ?ghoshal", "neha ?kakkar", "badshah", "sonu ?nigam", "lata ?mangeshkar", "kishore ?kumar",
    "habib ?wahid", "imran ?mahmudul", "tahsan", "minar ?rahman", "coke ?studio", "taylor ?swift", "justin ?bieber", "ed ?sheeran",
    "the ?weeknd", "billie ?eilish", "dua ?lipa", "eminem", "\\bdrake\\b", "ariana ?grande", "\\bbts\\b", "blackpink",
  ].join("|"),
  "i",
);

let blocked = new Set<string>();
let blockedAt = 0;
async function refreshBlocked() {
  if (Date.now() - blockedAt < 5 * 60_000) return;
  blockedAt = Date.now();
  const { data } = await adminClient().from("music_tracks").select("id").eq("active", false).like("id", "audius_%").limit(5000);
  blocked = new Set((data ?? []).map((r: { id: string }) => r.id));
}

function usable(t: T): boolean {
  if (t.is_stream_gated || t.is_delete || t.is_unlisted || t.is_available === false) return false;
  const d = Number(t.duration ?? 0);
  if (d < 15 || d > 600) return false;
  if (blocked.has(`audius_${t.id}`)) return false;
  const user = (t.user ?? {}) as Record<string, string>;
  const text = `${t.title ?? ""} ${t.tags ?? ""} ${t.orig_filename ?? ""} ${user.name ?? ""} ${user.handle ?? ""}`;
  return !COPIED.test(text);
}

function shape(t: T) {
  const art = (t.artwork ?? {}) as Record<string, string>;
  const user = (t.user ?? {}) as Record<string, string>;
  return {
    id: `audius_${t.id}`,
    source_id: t.id,
    title: String(t.title ?? "Untitled").slice(0, 120),
    artist: String(user.name ?? user.handle ?? "Unknown artist").slice(0, 80),
    cover_url: art["480x480"] ?? art["150x150"] ?? null,
    audio_url: `${API}/tracks/${t.id}/stream?app_name=${APP}`,
    duration_s: Number(t.duration ?? 0),
    plays: Number(t.play_count ?? 0),
  };
}

async function many(paths: string[]) {
  const lists = await Promise.all(paths.map((p) => get(p).catch(() => [] as T[])));
  const seen = new Set<unknown>();
  const out: ReturnType<typeof shape>[] = [];
  // interleave so every query shows up near the top
  for (let i = 0; i < 60; i++) {
    for (const l of lists) {
      const t = l[i];
      if (!t || seen.has(t.id) || !usable(t)) continue;
      seen.add(t.id);
      out.push(shape(t));
    }
  }
  return out.slice(0, 60);
}

const g = (genre: string, time = "week") => `/tracks/trending?time=${time}&genre=${encodeURIComponent(genre)}&limit=60`;
const TABS: Record<string, string[]> = {
  trending: ["/tracks/trending?time=week&limit=60"],
  pop: [g("Pop"), g("Pop", "month")],
  hiphop: [g("Hip-Hop/Rap"), g("Trap")],
  lofi: [g("Lo-Fi"), g("Lo-Fi", "month")],
  romantic: [g("R&B/Soul"), g("Acoustic")],
  chill: [g("Ambient"), g("Downtempo"), g("Acoustic", "month")],
  party: [g("Electronic"), g("House"), g("Dance & EDM")],
  world: [g("World", "month"), g("Folk", "month"), g("Devotional", "month")],
};

serve(async (req) => {
  await requireUser(req);
  await refreshBlocked().catch(() => {});
  const b = await req.json().catch(() => ({}));
  if (typeof b.use === "string" && /^[A-Za-z0-9]{1,20}$/.test(b.use)) {
    const [t] = await get(`/tracks/${b.use}`);
    if (!t || !usable(t)) throw new HttpError(404, "This song can't be used");
    const s = shape(t);
    const row = { id: s.id, title: s.title, artist: s.artist, audio_url: s.audio_url, cover_url: s.cover_url, duration_s: s.duration_s, active: true };
    const { error } = await adminClient().from("music_tracks").upsert(row, { onConflict: "id", ignoreDuplicates: true });
    if (error) throw new HttpError(500, error.message);
    return json({ track: { ...row, uses: 0 } });
  }
  if (typeof b.q === "string" && b.q.trim()) {
    const q = encodeURIComponent(b.q.trim().slice(0, 60));
    return json({ tracks: await many([`/tracks/search?query=${q}&limit=60`]) });
  }
  const tab = TABS[String(b.tab ?? "trending")] ? String(b.tab ?? "trending") : "trending";
  return json({ tracks: await many(TABS[tab]) });
});

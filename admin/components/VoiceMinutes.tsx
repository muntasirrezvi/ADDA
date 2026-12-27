"use client";
// Voice minutes of this month, for each voice server. Adda counts them itself (see migration voice_usage).
import { useState } from "react";
import { rpc } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Loading, useAsync } from "@/components/ui";

type P = { provider: "agora" | "livekit"; minutes: number; usd: number; used: number; days: { day: string; minutes: number }[] };
type V = { owner: boolean; active: string; month: string; providers: P[] };

const NAME = { agora: "Agora", livekit: "LiveKit" };
/** $ for each 1,000 minutes beyond the included ones (audio, list price). */
const RATE = { agora: 0.99, livekit: 0.5 };
const n = (v: number) => Math.round(v).toLocaleString("en-US");

function Server({ p, on, owner, save }: { p: P; on: boolean; owner: boolean; save: (m: number, usd: number, used: number | null) => void }) {
  const [edit, setEdit] = useState<{ m: string; usd: string; used: string } | null>(null);
  const left = Math.max(0, p.minutes - p.used);
  const over = Math.max(0, p.used - p.minutes);
  const cost = (over / 1000) * RATE[p.provider];
  const pct = p.minutes ? Math.min(100, (p.used / p.minutes) * 100) : p.used ? 100 : 0;
  const mx = Math.max(1, ...p.days.map((d) => d.minutes));
  const field = (label: string, key: "m" | "usd" | "used", hint?: string) => (
    <label style={{ display: "block", marginTop: 8, fontSize: 12 }}>
      {label}
      <input type="number" min="0" inputMode="decimal" placeholder={hint} value={edit![key]} onChange={(e) => setEdit({ ...edit!, [key]: e.target.value })} style={{ display: "block", width: "100%", marginTop: 4 }} />
    </label>
  );
  return (
    <div className="card">
      <h3>{on && <span className="dot" />} {NAME[p.provider]} <small>{on ? "in use now" : "not in use"}</small></h3>
      <div style={{ display: "flex", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <span><b style={{ fontSize: 26, color: over ? "#ff8aa5" : "var(--gold)" }}>{n(over || left)}</b> <small className="muted">{over ? "minutes over the limit" : "minutes left"}</small></span>
        <small className="muted">{n(p.used)} used of {n(p.minutes)}</small>
      </div>
      <div className="meter"><i style={{ width: `${pct}%` }} /></div>
      {(p.usd > 0 || over > 0) && (
        <small className="muted" style={{ display: "block", marginTop: 8 }}>
          {over > 0 && `Extra cost about $${cost.toFixed(2)}. `}
          {p.usd > 0 && `Money added $${p.usd.toFixed(2)}, about $${Math.max(0, p.usd - cost).toFixed(2)} left.`}
        </small>
      )}
      <div style={{ display: "flex", alignItems: "flex-end", gap: 3, height: 54, marginTop: 12 }} aria-label="Minutes per day, last 14 days">
        {p.days.map((d) => <i key={d.day} title={`${d.day}: ${n(d.minutes)} minutes`} style={{ flex: 1, height: `${Math.max(3, (d.minutes / mx) * 100)}%`, borderRadius: 3, background: d.minutes ? "linear-gradient(180deg,#ffd98a,#ff4f7b)" : "#ffffff14" }} />)}
      </div>
      <small className="muted">Last 14 days</small>
      {owner && !edit && <div style={{ marginTop: 10 }}><button type="button" className="btn ghost" onClick={() => setEdit({ m: String(p.minutes), usd: String(p.usd), used: "" })}>Change limit</button></div>}
      {edit && (
        <div>
          {field("Minutes this month (free + bought)", "m")}
          {field("Money added ($)", "usd")}
          {field(`Used so far, as ${NAME[p.provider]} shows it (optional)`, "used", n(p.used))}
          <div style={{ display: "flex", gap: 8, marginTop: 10 }}>
            <button type="button" className="btn gold" onClick={() => { save(Math.round(Number(edit.m) || 0), Number(edit.usd) || 0, edit.used === "" ? null : Number(edit.used)); setEdit(null); }}>Save</button>
            <button type="button" className="btn ghost" onClick={() => setEdit(null)}>Cancel</button>
          </div>
        </div>
      )}
    </div>
  );
}

export default function VoiceMinutes() {
  const run = useRun();
  const q = useAsync(() => rpc<V>("admin_voice_usage"));
  if (!q.data) return <Loading err={q.err} />;
  const v = q.data;
  return (
    <div style={{ marginTop: 14 }}>
      <h3 style={{ margin: "0 0 8px" }}>Voice minutes · {new Date(v.month).toLocaleDateString("en-GB", { month: "long", year: "numeric", timeZone: "UTC" })}</h3>
      <div className="g2e">
        {v.providers.map((p) => (
          <Server key={p.provider} p={p} on={p.provider === v.active} owner={v.owner}
            save={(m, usd, used) => run(async () => { await rpc("admin_set_voice_plan", { p_provider: p.provider, p_minutes: m, p_usd: usd, p_used: used }); q.reload(); }, "Saved")} />
        ))}
      </div>
      <small className="muted">Counted by Adda from room and call time, so it can differ a little from the provider&apos;s own dashboard.</small>
    </div>
  );
}

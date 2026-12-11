"use client";
import { useState } from "react";
import { fmt, rpc, supabase } from "@/lib/supabase";
import { Badge, Empty, Field, Loading, Modal, Page, useAsync } from "@/components/ui";
import { useRun } from "@/components/Shell";

type Reward = { kind: "level" | "wealth"; level: number; coins: number; vip: number; vip_days: number; items: [string, number][]; theme: string | null };
type Log = { id: number; user_id: string; username: string; public_id: number; source: string; xp: number; total: number; level: number; at: string };
type Sus = { user_id: string; username: string; public_id: number; xp: number; events: number; by_source: Record<string, number> };

const SETTINGS: [string, string][] = [
  ["level_xp_base", "XP for levels: Lv L needs this × (L-1)² XP"],
  ["level_max", "Highest level"],
  ["xp_alert_daily", "Flag a user who gets more XP than this in one day"],
  ["xp_rules", "XP each activity gives (and daily caps)"],
];

export default function Levels() {
  const run = useRun();
  const [tab, setTab] = useState<"rewards" | "xp" | "rules">("rewards");
  const [edit, setEdit] = useState<Reward | null>(null);
  const [who, setWho] = useState("");
  const [uid, setUid] = useState<string | null>(null);
  const rewards = useAsync(async () => {
    const { data, error } = await supabase.from("level_rewards").select("*").order("kind").order("level");
    if (error) throw error;
    return data as Reward[];
  }, []);
  const log = useAsync(() => rpc<{ rows: Log[]; suspicious: Sus[] }>("admin_xp_log", { p_user: uid, p_limit: 300 }), [uid]);
  const settings = useAsync(async () => {
    const { data, error } = await supabase.from("app_settings").select("key, value").in("key", SETTINGS.map((s) => s[0]));
    if (error) throw error;
    return Object.fromEntries((data ?? []).map((r) => [r.key, JSON.stringify(r.value, null, 1)])) as Record<string, string>;
  }, []);
  const [draft, setDraft] = useState<Record<string, string>>({});

  const findUser = () => run(async () => {
    const q = who.trim();
    if (!q) { setUid(null); return; }
    const { data } = await supabase.from("profiles").select("id").or(`username.eq.${q},public_id.eq.${Number(q) || 0}`).limit(1);
    if (!data?.length) throw new Error("No user with that name or ID");
    setUid(data[0].id);
  });

  return (
    <Page title="Levels & XP" sub="ID level rewards, wealth rewards, the XP rules, and every XP users got (with a flag for suspicious amounts).">
      <div className="row mb" style={{ gap: 8 }}>
        <button className={tab === "rewards" ? "gold" : "ghost"} onClick={() => setTab("rewards")}>Rewards</button>
        <button className={tab === "xp" ? "gold" : "ghost"} onClick={() => setTab("xp")}>XP log {log.data?.suspicious.length ? <Badge tone="red">{log.data.suspicious.length} flagged</Badge> : null}</button>
        <button className={tab === "rules" ? "gold" : "ghost"} onClick={() => setTab("rules")}>XP rules</button>
      </div>

      {tab === "rewards" && (rewards.loading || !rewards.data ? <Loading err={rewards.err} /> : (<>
        <div className="row mb"><button onClick={() => setEdit({ kind: "level", level: 1, coins: 0, vip: 0, vip_days: 0, items: [], theme: null })}>+ Add reward</button>
          <span className="muted sm">Given automatically, once, when a user reaches the level.</span></div>
        <div className="card tw"><table>
          <thead><tr><th>Type</th><th>Level</th><th>Coins</th><th>VIP</th><th>Items (days)</th><th>Theme</th><th /></tr></thead>
          <tbody>{rewards.data.map((r) => (
            <tr key={r.kind + r.level}>
              <td><Badge tone={r.kind === "wealth" ? "gold" : ""}>{r.kind}</Badge></td><td><b>{r.level}</b></td><td>{fmt(r.coins)}</td>
              <td>{r.vip ? `SVIP ${r.vip} · ${r.vip_days}d` : "—"}</td>
              <td className="sm">{r.items.map(([i, d]) => `${i} (${d}d)`).join(", ") || "—"}</td><td>{r.theme ?? "—"}</td>
              <td><button className="sm" onClick={() => setEdit(r)}>Edit</button></td>
            </tr>))}</tbody>
        </table></div>
      </>))}

      {tab === "xp" && (log.loading || !log.data ? <Loading err={log.err} /> : (<>
        {log.data.suspicious.length > 0 && (<>
          <h3>Flagged today</h3>
          <div className="card tw mb"><table>
            <thead><tr><th>User</th><th>ID</th><th>XP today</th><th>Events</th><th>From</th><th /></tr></thead>
            <tbody>{log.data.suspicious.map((s) => (
              <tr key={s.user_id}><td><b>{s.username}</b></td><td>{s.public_id}</td><td style={{ color: "#e85a4a" }}>{fmt(s.xp)}</td><td>{s.events}</td>
                <td className="sm">{Object.entries(s.by_source).map(([k, v]) => `${k} ${v}`).join(", ")}</td>
                <td><button className="sm ghost" onClick={() => setUid(s.user_id)}>See log</button></td></tr>))}</tbody>
          </table></div>
        </>)}
        <form className="row mb" onSubmit={(e) => { e.preventDefault(); findUser(); }}>
          <input placeholder="Username or user ID (empty = everyone)" value={who} onChange={(e) => setWho(e.target.value)} style={{ maxWidth: 320 }} />
          <button>Show</button>{uid && <button type="button" className="ghost" onClick={() => { setUid(null); setWho(""); }}>Everyone</button>}
        </form>
        {!log.data.rows.length ? <Empty>No XP yet</Empty> : (
          <div className="card tw"><table>
            <thead><tr><th>When</th><th>User</th><th>From</th><th>XP</th><th>Total</th><th>Level</th></tr></thead>
            <tbody>{log.data.rows.map((r) => (
              <tr key={r.id}><td className="sm">{new Date(r.at).toLocaleString()}</td><td>{r.username} <span className="muted sm">#{r.public_id}</span></td>
                <td>{r.source}</td><td>+{r.xp}</td><td>{fmt(r.total)}</td><td>{r.level}</td></tr>))}</tbody>
          </table></div>)}
      </>))}

      {tab === "rules" && (settings.loading || !settings.data ? <Loading err={settings.err} /> : (
        <div className="grid">{SETTINGS.map(([k, hint]) => (
          <div className="card" key={k}>
            <Field label={k} hint={hint}>
              <textarea rows={k === "xp_rules" ? 10 : 1} value={draft[k] ?? settings.data![k] ?? ""} onChange={(e) => setDraft({ ...draft, [k]: e.target.value })} style={{ fontFamily: "monospace", width: "100%" }} />
            </Field>
            <button className="sm" onClick={() => run(async () => {
              await rpc("admin_set_setting", { p_key: k, p_value: JSON.parse(draft[k] ?? settings.data![k]) });
              settings.reload();
            }, "Saved")}>Save</button>
          </div>))}</div>
      ))}

      {edit && <RewardModal r={edit} onClose={() => { setEdit(null); rewards.reload(); }} />}
    </Page>
  );
}

function RewardModal({ r, onClose }: { r: Reward; onClose: () => void }) {
  const run = useRun();
  const [v, setV] = useState({ ...r, itemsText: r.items.map(([i, d]) => `${i}:${d}`).join(", ") });
  const save = () => run(async () => {
    const items = v.itemsText.split(",").map((s) => s.trim()).filter(Boolean).map((s) => { const [i, d] = s.split(":"); return [i.trim(), Number(d) || 7]; });
    await rpc("admin_level_reward_set", { p_kind: v.kind, p_level: Number(v.level), p_coins: Number(v.coins), p_vip: Number(v.vip), p_vip_days: Number(v.vip_days), p_items: items, p_theme: v.theme ?? "" });
    onClose();
  }, "Reward saved");
  return (
    <Modal title="Level reward" onClose={onClose}>
      <div className="grid g2">
        <Field label="Type"><select value={v.kind} onChange={(e) => setV({ ...v, kind: e.target.value as Reward["kind"] })}><option value="level">ID level</option><option value="wealth">Wealth level</option></select></Field>
        <Field label="Level"><input type="number" value={v.level} onChange={(e) => setV({ ...v, level: Number(e.target.value) })} /></Field>
        <Field label="Coins"><input type="number" value={v.coins} onChange={(e) => setV({ ...v, coins: Number(e.target.value) })} /></Field>
        <Field label="Theme id" hint="optional, kept forever"><input value={v.theme ?? ""} onChange={(e) => setV({ ...v, theme: e.target.value })} /></Field>
        <Field label="SVIP level"><input type="number" value={v.vip} onChange={(e) => setV({ ...v, vip: Number(e.target.value) })} /></Field>
        <Field label="SVIP days"><input type="number" value={v.vip_days} onChange={(e) => setV({ ...v, vip_days: Number(e.target.value) })} /></Field>
      </div>
      <Field label="Items" hint="frame or entrance ids with days, e.g. frame_ice:3, ent_city_car:7">
        <input value={v.itemsText} onChange={(e) => setV({ ...v, itemsText: e.target.value })} />
      </Field>
      <div className="row end"><button className="gold" onClick={save}>Save</button></div>
    </Modal>
  );
}

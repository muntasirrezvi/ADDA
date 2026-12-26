"use client";
import { useState } from "react";
import { rpc, supabase, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A } from "@/lib/art";
import { face, LockTag, useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

type Person = { username: string; public_id: number; avatar_url?: string | null; avatar_preset?: number | null };
type R = { id: number; reason: string; details: string | null; status: string; action: string | null; created_at: string; target_user: string | null; target_room: number | null; target_reel: string | null; shots?: string[] | null;
  reporter: { username: string } | null; target: Person | null };
type Ap = { id: number; shots?: string[] | null; message: string; status: string; created_at: string; user: (Person & { banned_until: string | null; muted_until: string | null }) | null };

/** Screenshots are private: each one is opened with a link that works for one hour. */
function Shots({ paths }: { paths?: string[] | null }) {
  const links = useAsync(async () => {
    if (!paths?.length) return [];
    const { data, error } = await supabase.storage.from("evidence").createSignedUrls(paths, 3600);
    if (error) throw error;
    return data.map((d) => d.signedUrl).filter((u): u is string => !!u);
  }, [paths?.join()]);
  if (!paths?.length) return null;
  return (
    <div style={{ display: "flex", gap: 8, width: "100%" }}>
      {(links.data ?? []).map((u) => (
        <a key={u} href={u} target="_blank" rel="noreferrer"><img src={u} alt="screenshot" style={{ width: 64, height: 64, objectFit: "cover", borderRadius: 10 }} /></a>
      ))}
      {links.err && <small>Screenshots could not be opened</small>}
    </div>
  );
}

export default function Reports() {
  const run = useRun();
  const ask = useAsk();
  const me = useMe()!;
  const k = roleKey(me);
  const perm = k === "superadmin" || k === "admin";
  const [status, setStatus] = useState("new");
  const reports = useAsync(async () => {
    const { data, error } = await supabase.from("reports").select("*, reporter:profiles!reports_reporter_id_fkey(username), target:profiles!reports_target_user_fkey(username, public_id)").eq("status", status).order("id", { ascending: false }).limit(200);
    if (error) throw error;
    return data as unknown as R[];
  }, [status]);
  const appeals = useAsync(async () => {
    const { data, error } = await supabase.from("ban_appeals").select("*, user:profiles!ban_appeals_user_id_fkey(username, public_id, avatar_url, avatar_preset, banned_until, muted_until)").eq("status", "open").order("id").limit(100);
    if (error) throw error;
    return data as unknown as Ap[];
  });
  const act = (id: number, action: string, ok: string, days = 0) => run(async () => { await rpc("admin_resolve_report", { p_report: id, p_action: action, p_ban_days: days }); reports.reload(); }, ok);
  const decide = (a: Ap, lift: boolean) => run(async () => { await rpc("admin_decide_appeal", { p_id: a.id, p_lift: lift }); appeals.reload(); }, lift ? "Ban lifted" : "Ban kept");
  const who = (r: R) => (r.target ? `${r.target.username} · ID ${r.target.public_id}` : r.target_room ? `Room #${r.target_room}` : r.target_reel ? "A reel" : "Someone");

  return (
    <div className="g2e" style={{ marginTop: 0 }}>
      <div className="card">
        <h3>{status === "new" ? "Open reports" : status === "actioned" ? "Actioned reports" : "Dismissed reports"}</h3>
        <div className="tabs">{[["new", "Open"], ["actioned", "Actioned"], ["dismissed", "Dismissed"]].map(([s, l]) => <button type="button" key={s} className={"btn ghost" + (s === status ? " on" : "")} style={s === status ? { borderColor: "var(--gold)", color: "var(--gold)" } : undefined} onClick={() => setStatus(s)}>{l}</button>)}</div>
        {reports.loading || reports.err ? <Loading err={reports.err} /> : !reports.data?.length ? <div className="empty"><img src={A.flag} alt="" />No reports here</div> : (
          <div className="list">{reports.data.map((r) => (
            <div key={r.id} style={{ flexWrap: "wrap" }}>
              <img src={A.flag} alt="" />
              <div className="t" style={{ minWidth: 160 }}><b>{r.reason}</b><small>{who(r)} · by {r.reporter?.username ?? "deleted user"} · {when(r.created_at)}</small>{r.details && <small>“{r.details}”</small>}</div>
              <Shots paths={r.shots} />
              {r.status === "new" ? (
                <div className="acts">
                  {r.target_user && <>
                    <button type="button" className="btn ghost" onClick={() => act(r.id, "warn", "Warning sent")}>Warn</button>
                    <button type="button" className="btn red" onClick={() => ask(`Ban ${r.target?.username}?`, perm ? "They stay banned until an appeal is approved." : "Banned for 30 days. They can appeal.", "gavel", () => act(r.id, "ban", "Banned", perm ? 36500 : 30))}>{perm ? "Ban" : "Ban 30d"}</button>
                  </>}
                  {r.target_room && <button type="button" className="btn red" onClick={() => ask("Suspend this room?", "It disappears from the app.", "warn", () => act(r.id, "suspend_room", "Room suspended"))}>Suspend room</button>}
                  {r.target_reel && <button type="button" className="btn red" onClick={() => ask("Remove this reel?", "It disappears from the app.", "warn", () => act(r.id, "remove_reel", "Reel removed"))}>Remove reel</button>}
                  <button type="button" className="btn ghost" onClick={() => act(r.id, "dismiss", "Dismissed")}>Dismiss</button>
                </div>
              ) : <span className="chip ok">{r.action}</span>}
            </div>
          ))}</div>
        )}
      </div>
      <div className="card">
        <h3>Ban appeals</h3>
        {appeals.loading || appeals.err ? <Loading err={appeals.err} /> : !appeals.data?.length ? <div className="empty"><img src={A.gavel} alt="" />No appeals waiting</div> : (
          <div className="list">{appeals.data.map((a) => (
            <div key={a.id} style={{ flexWrap: "wrap" }}>
              <img src={face(a.user ?? {})} alt="" style={{ borderRadius: "50%" }} />
              <div className="t" style={{ minWidth: 160 }}><b>{a.user?.username} · {a.user?.banned_until && new Date(a.user.banned_until) > new Date() ? "Banned" : "Muted"}</b><small style={{ whiteSpace: "pre-line" }}>“{a.message}”</small></div>
              <Shots paths={a.shots} />
              <div className="acts">
                <button type="button" className="btn ghost" onClick={() => decide(a, false)}>Keep</button>
                <button type="button" className="btn green" onClick={() => decide(a, true)}>Lift</button>
              </div>
            </div>
          ))}</div>
        )}
        {!perm && <div style={{ marginTop: 10 }}><LockTag>Permanent bans need Admin or Super Admin</LockTag></div>}
      </div>
    </div>
  );
}

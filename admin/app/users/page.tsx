"use client";
import Link from "next/link";
import { useState } from "react";
import { amount, fmt, money, rpc, supabase, when } from "@/lib/supabase";
import { useEffect } from "react";
import { giveableRoles, ROLE_LABEL, roleKey, useMe, useRun } from "@/components/Shell";
import { UserActions } from "@/components/UserActions";
import { face, LockTag, RoleBadge, useAsk } from "@/components/kit";
import { Badge, Empty, Field, Loading, Modal, Page, useAsync } from "@/components/ui";

type U = {
  id: string; public_id: number; username: string; email: string | null; phone: string | null; role: string; coins: number; diamonds: number;
  lifetime_usd: number; wealth_level: number; verified: boolean; banned_until: string | null; deleted_at: string | null; created_at: string; archived_at: string | null; is_owner?: boolean;
};
type Extra = { avatar_url: string | null; avatar_preset: number | null; muted_until: string | null };
type List = { total: number; rows: U[]; active: number; archived: number };
const PER = 50;

export default function Users() {
  const run = useRun();
  const [q, setQ] = useState("");
  const [term, setTerm] = useState("");
  const [archived, setArchived] = useState(false);
  const [sort, setSort] = useState<"name" | "new">("name");
  const [page, setPage] = useState(0);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [sel, setSel] = useState<U | null>(null);
  const me = useMe()!;
  const ask = useAsk();
  const phoneOk = roleKey(me) === "superadmin" || roleKey(me) === "admin";
  const permBan = phoneOk;
  // the search box in the top bar lands here
  useEffect(() => {
    const take = () => { const t = sessionStorage.getItem("adda-search"); if (t === null) return; sessionStorage.removeItem("adda-search"); setQ(t); setTerm(t); setPage(0); };
    take();
    window.addEventListener("adda-search", take);
    return () => window.removeEventListener("adda-search", take);
  }, []);
  const { data, loading, err, reload } = useAsync(
    () => rpc<List>("admin_list_users", { p_q: term, p_archived: archived, p_sort: sort, p_offset: page * PER, p_limit: PER }),
    [term, archived, sort, page],
  );
  const ids = (data?.rows ?? []).map((u) => u.id);
  const extra = useAsync(async () => {
    if (!ids.length) return {} as Record<string, Extra>;
    const { data: r } = await supabase.from("profiles").select("id, avatar_url, avatar_preset, muted_until, official").in("id", ids);
    return Object.fromEntries((r ?? []).map((x) => [x.id, x])) as Record<string, Extra>;
  }, [ids.join(",")]);
  const again = () => { reload(); extra.reload(); };
  const giveRole = (u: U, r: string) => ask(r === "user" ? `Remove ${u.username}'s role?` : `Make ${u.username} ${ROLE_LABEL[r] ?? r}?`,
    r === "user" ? "They become a normal user again." : "The badge and dashboard for this role are added to their account.", "shieldfam",
    () => run(async () => { await rpc("admin_set_role", { p_user: u.id, p_role: r }); again(); }, r === "user" ? "Role removed" : `${ROLE_LABEL[r] ?? r} given`));
  const mute = (u: U, on: boolean) => run(async () => { await rpc("admin_mute", { p_user: u.id, p_hours: on ? 24 : 0 }); again(); }, on ? `${u.username} muted for 24 hours` : `${u.username} can write again`);
  const ban = (u: U) => ask(`Ban ${u.username}?`, permBan ? "They will not be able to use Adda until an appeal is approved." : "You can ban for up to 30 days.", "gavel",
    () => run(async () => { await rpc("admin_ban", { p_user: u.id, p_days: permBan ? 36500 : 30, p_reason: "community rules" }); again(); }, permBan ? "Banned" : "Banned for 30 days"));
  const unban = (u: U) => run(async () => { await rpc("admin_ban", { p_user: u.id, p_days: 0, p_reason: "unban" }); again(); }, "Ban lifted");
  const pages = Math.max(1, Math.ceil((data?.total ?? 0) / PER));
  const reset = () => { setPage(0); setPicked(new Set()); };
  const toggle = (id: string) => setPicked((s) => { const n = new Set(s); if (n.has(id)) n.delete(id); else n.add(id); return n; });
  const move = (ids: string[] | null, on: boolean, tests = false) => run(async () => {
    await rpc("admin_archive_users", { p_ids: ids, p_on: on, p_tests: tests });
    setPicked(new Set());
    reload();
  }, on ? "Moved to archive" : "Back in the user list");

  return (
    <Page title="Users" sub="Every user, A to Z, page by page. Search by username, email, phone or user ID. Test-drive accounts go to the Archive by themselves.">
      <div className="row mb" style={{ flexWrap: "wrap", gap: 8 }}>
        <button className={archived ? "ghost" : "gold"} onClick={() => { setArchived(false); reset(); }}>Users ({fmt(data?.active ?? 0)})</button>
        <button className={archived ? "gold" : "ghost"} onClick={() => { setArchived(true); reset(); }}>Archive ({fmt(data?.archived ?? 0)})</button>
        <form className="row" onSubmit={(e) => { e.preventDefault(); setTerm(q.trim()); reset(); }} style={{ flex: 1, minWidth: 260 }}>
          <input placeholder="Search…" value={q} onChange={(e) => setQ(e.target.value)} style={{ maxWidth: 320 }} />
          <button>Search</button>
          {term && <button type="button" className="ghost" onClick={() => { setQ(""); setTerm(""); reset(); }}>Clear</button>}
        </form>
        <select value={sort} onChange={(e) => { setSort(e.target.value as "name" | "new"); reset(); }} style={{ width: 150 }}>
          <option value="name">Name A → Z</option><option value="new">Newest first</option>
        </select>
      </div>
      <div className="row mb" style={{ gap: 8, flexWrap: "wrap" }}>
        {picked.size > 0 && (archived
          ? <button className="sm" onClick={() => move([...picked], false)}>Restore {picked.size} selected</button>
          : <button className="sm" onClick={() => move([...picked], true)}>Archive {picked.size} selected</button>)}
        {!archived && <button className="sm ghost" onClick={() => move(null, true, true)}>Archive all test-drive accounts</button>}
        <span className="muted sm" style={{ marginLeft: "auto" }}>{fmt(data?.total ?? 0)} {archived ? "archived" : "users"} · page {page + 1} of {pages}</span>
      </div>
      {loading || err ? <Loading err={err} /> : !data?.rows.length ? <Empty>No users found</Empty> : (
        <div className="card">
          <h3>{archived ? "Archived users" : "All users"} <small>{data.rows.length} shown · {fmt(data.total)} total</small></h3>
          <div className="tw">
            <table className="tbl">
              <thead><tr><th>User</th><th>Role</th><th>Level</th><th>Coins</th><th>Phone</th><th>Status</th><th>Actions</th></tr></thead>
              <tbody>
                {data.rows.map((u, i) => {
                  const x = extra.data?.[u.id];
                  const banned = !!u.banned_until && new Date(u.banned_until) > new Date();
                  const muted = !!x?.muted_until && new Date(x.muted_until) > new Date();
                  const role = u.is_owner ? "superadmin" : u.role;
                  const gives = u.id === me.id || u.is_owner ? [] : giveableRoles(me, u.role).filter((r) => r !== u.role);
                  return (
                    <tr key={u.id} style={{ ["--i" as string]: i }}>
                      <td><div className="who">
                        <input type="checkbox" checked={picked.has(u.id)} onChange={() => toggle(u.id)} aria-label={"Pick " + u.username} />
                        <img src={face(x ?? { id: u.id })} alt="" />
                        <div><Link href={`/users/view/?id=${u.id}`}><b>{u.username}</b></Link><small>ID {u.public_id}{u.verified ? " · verified" : ""}</small></div>
                      </div></td>
                      <td><RoleBadge role={role} /></td>
                      <td style={{ whiteSpace: "nowrap" }}>Lv {u.wealth_level}</td>
                      <td style={{ whiteSpace: "nowrap" }}>{fmt(u.coins)}</td>
                      <td>{phoneOk ? u.phone ?? "—" : <LockTag>Hidden</LockTag>}</td>
                      <td>{u.deleted_at ? <span className="chip wait">Deleted</span> : banned ? <span className="chip bad">Banned</span> : muted ? <span className="chip wait">Muted</span> : <span className="chip ok">Active</span>}</td>
                      <td><div className="acts">
                        {gives.length > 0 && <select className="rs" style={{ width: 120 }} value="" onChange={(e) => e.target.value && giveRole(u, e.target.value)}><option value="">Give role…</option>{gives.map((r) => <option key={r} value={r}>{r === "user" ? "Remove role" : ROLE_LABEL[r] ?? r}</option>)}</select>}
                        <button type="button" className="btn ghost" onClick={() => mute(u, !muted)}>{muted ? "Unmute" : "Mute"}</button>
                        {banned ? <button type="button" className="btn green" onClick={() => unban(u)}>Lift</button> : <button type="button" className="btn red" onClick={() => ban(u)}>Ban</button>}
                        <button type="button" className="btn ghost" title="More: coins, password, badge, ID" aria-label={"More actions for " + u.username} onClick={() => setSel(u)}>⋯</button>
                        {archived && <button type="button" className="btn ghost" onClick={() => move([u.id], false)}>Restore</button>}
                      </div></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <small className="muted">You can give: {giveableRoles(me, "user").filter((r) => r !== "user").map((r) => ROLE_LABEL[r] ?? r).join(", ") || "no roles"}. The matching dashboard is added to their app account automatically, and nothing else.</small>
        </div>
      )}
      <div className="row end" style={{ marginTop: 12, gap: 6, flexWrap: "wrap" }}>
        <button className="sm ghost" disabled={page === 0} onClick={() => { setPage(0); setPicked(new Set()); }}>« First</button>
        <button className="sm ghost" disabled={page === 0} onClick={() => { setPage(page - 1); setPicked(new Set()); }}>‹ Prev</button>
        {Array.from({ length: pages }, (_, k) => k).filter((k) => Math.abs(k - page) <= 3 || k === 0 || k === pages - 1).map((k) => (
          <button key={k} className={k === page ? "sm gold" : "sm ghost"} onClick={() => { setPage(k); setPicked(new Set()); }}>{k + 1}</button>
        ))}
        <button className="sm ghost" disabled={page >= pages - 1} onClick={() => { setPage(page + 1); setPicked(new Set()); }}>Next ›</button>
        <button className="sm ghost" disabled={page >= pages - 1} onClick={() => { setPage(pages - 1); setPicked(new Set()); }}>Last »</button>
      </div>
      {sel && <UserActions u={sel} onClose={() => { setSel(null); reload(); }} />}
    </Page>
  );
}

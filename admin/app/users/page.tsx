"use client";
import Link from "next/link";
import { useState } from "react";
import { amount, fmt, money, rpc, supabase, when } from "@/lib/supabase";
import { useEffect } from "react";
import { giveableRoles, ROLE_LABEL, roleKey, useMe, useRun } from "@/components/Shell";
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
      {sel && <UserModal u={sel} onClose={() => { setSel(null); reload(); }} />}
    </Page>
  );
}

function status(u: U) {
  if (u.deleted_at) return <Badge tone="dim">Deleted</Badge>;
  if (u.banned_until && new Date(u.banned_until) > new Date()) return <Badge tone="red">Banned</Badge>;
  return <Badge tone="green">Active</Badge>;
}

function UserModal({ u, onClose }: { u: U; onClose: () => void }) {
  const run = useRun();
  const me = useMe();
  const sup = me?.role === "admin";
  const [delta, setDelta] = useState("");
  const [dia, setDia] = useState("");
  const [reason, setReason] = useState("");
  const [days, setDays] = useState("7");
  const [banReason, setBanReason] = useState("");
  const [role, setRole] = useState(u.role);
  const [newId, setNewId] = useState(String(u.public_id));
  const [newPw, setNewPw] = useState("");
  const tx = useAsync(async () => {
    const { data } = await supabase.from("transactions").select("id, kind, coins, diamonds, ref, created_at").eq("user_id", u.id).order("id", { ascending: false }).limit(30);
    return data ?? [];
  });

  return (
    <Modal title={`${u.username} · ${u.public_id}`} onClose={onClose} wide>
      <div className="row end mb"><Link href={`/users/view/?id=${u.id}`}><button className="sm ghost">Open full profile & activity →</button></Link></div>
      <div className="grid g2">
        <div className="form">
          <dl className="kv">
            <dt>Email</dt><dd>{u.email ?? "—"}</dd><dt>Phone</dt><dd>{u.phone ?? "—"}</dd>
            <dt>Coins</dt><dd>{fmt(u.coins)}</dd><dt>Diamonds</dt><dd>{fmt(u.diamonds)}</dd>
            <dt>Total recharged</dt><dd>{money(u.lifetime_usd)}</dd><dt>Joined</dt><dd>{when(u.created_at)}</dd>
            <dt>Banned until</dt><dd>{when(u.banned_until)}</dd><dt>Status</dt><dd>{status(u)}</dd>
          </dl>
          {sup && (
            <div className="card">
              <h3 className="mb">Give or take coins & diamonds</h3>
              <p className="muted sm" style={{ marginTop: 0 }}>No limit. Use a minus sign to take back (e.g. -50000). The person gets a notification when you give.</p>
              <div className="row">
                <input type="number" placeholder="Coins, e.g. 1000000" value={delta} onChange={(e) => setDelta(e.target.value)} style={{ flex: 1 }} />
                <input type="number" placeholder="Diamonds, e.g. 50" value={dia} onChange={(e) => setDia(e.target.value)} style={{ flex: 1 }} />
              </div>
              <input placeholder="Reason (optional, shown in the log)" value={reason} onChange={(e) => setReason(e.target.value)} style={{ marginTop: 8, width: "100%" }} />
              <div className="row end" style={{ marginTop: 8 }}>
                {[1000000, 10000000, 100000000].map((v) => <button key={v} className="sm ghost" onClick={() => setDelta(String(v))}>{fmt(v)}</button>)}
                <button className="gold sm" onClick={() => run(async () => { await rpc("admin_grant", { p_user: u.id, p_coins: amount(delta, "Coins", true), p_diamonds: amount(dia, "Diamonds", true), p_reason: reason }); onClose(); }, "Wallet updated")}>Apply</button>
              </div>
            </div>
          )}
          <div className="card">
            <h3 className="mb">Ban</h3>
            <div className="row">
              <select value={days} onChange={(e) => setDays(e.target.value)} style={{ flex: 1 }}>
                <option value="1">1 day</option><option value="7">7 days</option><option value="30">30 days</option><option value="36500">Permanent</option>
              </select>
              <input placeholder="Reason" value={banReason} onChange={(e) => setBanReason(e.target.value)} style={{ flex: 2 }} />
            </div>
            <div className="row end" style={{ marginTop: 8 }}>
              <button className="ghost sm" onClick={() => run(async () => { await rpc("admin_ban", { p_user: u.id, p_days: 0, p_reason: "unban" }); onClose(); }, "Unbanned")}>Unban</button>
              <button className="red sm" onClick={() => run(async () => { await rpc("admin_ban", { p_user: u.id, p_days: Number(days), p_reason: banReason }); onClose(); }, "User banned")}>Ban</button>
            </div>
          </div>
          {me?.is_owner && (
            <div className="card" style={{ borderColor: "#6b4a12" }}>
              <h3 className="mb">👑 Owner only: login & account</h3>
              <p className="muted sm" style={{ marginTop: 0 }}>Signs in with <b>{u.email ?? "—"}</b> or <b>{u.phone ?? "—"}</b>. Passwords are locked away and can't be seen by anyone — you can set a new one and tell the person.</p>
              <div className="row">
                <input type="text" placeholder="New password (8+ characters)" value={newPw} onChange={(e) => setNewPw(e.target.value)} style={{ flex: 1 }} />
                <button className="sm" onClick={() => run(async () => {
                  const { error } = await supabase.functions.invoke("account-help", { body: { action: "owner_password", user_id: u.id, password: newPw } });
                  if (error) throw new Error((await error.context?.json?.().catch(() => null))?.error ?? error.message);
                  setNewPw("");
                }, "New password set — tell the person")}>Set password</button>
              </div>
              <div className="row end" style={{ marginTop: 10 }}>
                <button className="red sm" onClick={() => run(async () => {
                  if (!confirm(`Delete ${u.username}'s account (ID ${u.public_id})? They will be signed out and can never sign in again. Their coin history is kept for your records.`)) return;
                  const reason = prompt("Reason (kept in the log)") ?? "";
                  const { error } = await supabase.functions.invoke("account-help", { body: { action: "owner_delete", user_id: u.id, reason } });
                  if (error) throw new Error((await error.context?.json?.().catch(() => null))?.error ?? error.message);
                  onClose();
                }, "Account deleted")}>Delete account</button>
              </div>
            </div>
          )}
          {sup && (
            <Field label="Adda ID" hint="Give a special ID (e.g. 777 or 888888). Works for your own account too. Taken IDs are refused.">
              <div className="row">
                <input type="number" value={newId} onChange={(e) => setNewId(e.target.value)} style={{ flex: 1 }} />
                <button className="sm" onClick={() => run(async () => { await rpc("admin_set_public_id", { p_user: u.id, p_new: Number(newId) }); onClose(); }, "ID changed")}>Change ID</button>
              </div>
            </Field>
          )}
          {u.id !== me?.id && !u.is_owner && giveableRoles(me, u.role).length > 1 && (
            <Field label="Role" hint="Super Admin (owner) > Admin > Superintendent > BD > Moderator > Agent > Host > User. You can only give roles below your own. Each role shows its own badge on the person's profile.">
              <div className="row">
                <select value={role} onChange={(e) => setRole(e.target.value)} style={{ flex: 1 }}>{Array.from(new Set([u.role, ...giveableRoles(me, u.role)])).map((r) => <option key={r} value={r}>{ROLE_LABEL[r] ?? r}</option>)}</select>
                <button className="sm" onClick={() => run(() => rpc("admin_set_role", { p_user: u.id, p_role: role }), "Role changed")}>Save role</button>
              </div>
            </Field>
          )}
          {me?.role === "admin" && (me.is_owner || (u.role !== "admin" && !u.is_owner)) && <BadgeCard u={u} />}
          {["admin", "superintendent", "bd", "moderator"].includes(me?.role ?? "") && !u.is_owner && <OfficialCard u={u} sup={!!me?.is_owner} />}
        </div>
        <div>
          <h3 className="mb">Recent coin activity</h3>
          {tx.loading ? <Loading /> : !tx.data?.length ? <Empty /> : (
            <div className="card tw" style={{ maxHeight: 520 }}>
              <table>
                <thead><tr><th>When</th><th>Type</th><th>Coins</th><th>Diamonds</th></tr></thead>
                <tbody>{tx.data.map((t) => (
                  <tr key={t.id}><td className="sm">{when(t.created_at)}</td><td className="sm">{t.kind.replace("_", " ")}</td>
                    <td style={{ color: t.coins < 0 ? "#f08aa0" : t.coins > 0 ? "#6fd6b5" : undefined }}>{t.coins ? fmt(t.coins) : ""}</td><td>{t.diamonds ? fmt(t.diamonds) : ""}</td></tr>
                ))}</tbody>
              </table>
            </div>
          )}
        </div>
      </div>
    </Modal>
  );
}


/** Official frames: staff can give them to people below their own level; only the owner gives the Super Admin frame. People can't buy or take them. */
const OFFICIAL_FRAMES: [string, string][] = [["frame_official", "Official frame (+ Official Admin badge)"], ["frame_high_roller", "High Roller frame"], ["frame_superintendent", "Superintendent frame"], ["frame_bd", "BD frame"], ["frame_moderator", "Moderator frame"], ["frame_super_admin", "Super Admin frame (owner only)"]];

const BADGES: [string, string][] = [
  ["", "Auto (by role)"], ["official", "Official Admin"], ["manager", "Superintendent"], ["bd", "BD"],
  ["moderator", "Moderator"], ["agent", "Official Agent"], ["host", "Verified Host"], ["none", "No badge"],
];

/** Badge on its own (role stays the same). Owner and admins; admins only for people below them. */
function BadgeCard({ u }: { u: U }) {
  const run = useRun();
  const cur = useAsync(async () => ((await rpc("admin_user_detail", { p_user: u.id })) as { profile?: { badge?: string | null } })?.profile?.badge ?? "", [u.id]);
  const [badge, setBadge] = useState<string | null>(null);
  const value = badge ?? cur.data ?? "";
  return (
    <Field label="Badge" hint="Shows in front of the name and on the profile. Auto = the badge of their role. Giving a badge does not change the role or its powers.">
      <div className="row">
        <select value={value} onChange={(e) => setBadge(e.target.value)} style={{ flex: 1 }}>{BADGES.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>
        <button className="sm" onClick={() => run(() => rpc("admin_set_badge", { p_user: u.id, p_badge: value }), "Badge saved")}>Save badge</button>
      </div>
    </Field>
  );
}

function OfficialCard({ u, sup }: { u: U; sup: boolean }) {
  const run = useRun();
  const [item, setItem] = useState("frame_official");
  const [days, setDays] = useState("365");
  const [wear, setWear] = useState(true);
  const list = useAsync(async () => {
    const all = (await rpc("admin_officials")) as { id: string; official: boolean; wearing: string | null; frames: Record<string, string> | null }[];
    return all.find((x) => x.id === u.id) ?? null;
  }, [u.id]);
  const mine = list.data;
  const frames = Object.entries(mine?.frames ?? {});
  return (
    <div className="card" style={{ borderColor: "#6b4a12" }}>
      <h3 className="mb">✨ Official frame & badge</h3>
      <p className="mute" style={{ marginTop: 0 }}>
        {mine?.official ? "This person is Official (Official Admin badge before their name)." : "Not official."}
        {frames.length ? " Frames: " + frames.map(([k, v]) => `${OFFICIAL_FRAMES.find((f) => f[0] === k)?.[1].split(" (")[0] ?? k} until ${when(v)}`).join(" · ") : ""}
        {mine?.wearing ? ` · wearing ${mine.wearing}` : ""}
      </p>
      <div className="row" style={{ flexWrap: "wrap", gap: 8 }}>
        <select value={item} onChange={(e) => setItem(e.target.value)} style={{ flex: 2, minWidth: 220 }}>
          {OFFICIAL_FRAMES.filter(([k]) => sup || k !== "frame_super_admin").map(([k, label]) => <option key={k} value={k}>{label}</option>)}
        </select>
        <input value={days} onChange={(e) => setDays(e.target.value)} placeholder="days" style={{ width: 80 }} />
        <label className="row" style={{ gap: 4 }}><input type="checkbox" checked={wear} onChange={(e) => setWear(e.target.checked)} /> put it on now</label>
        <button className="sm" onClick={() => run(async () => { await rpc("admin_official_give", { p_user: u.id, p_item: item, p_days: Number(days), p_wear: wear }); list.reload(); }, "Official frame given")}>Give</button>
        {frames.length > 0 && (
          <button className="sm danger" onClick={() => run(async () => { await rpc("admin_official_remove", { p_user: u.id, p_item: null }); list.reload(); }, "Official frames removed")}>Remove all</button>
        )}
      </div>
    </div>
  );
}

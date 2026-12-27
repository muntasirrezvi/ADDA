"use client";
import Link from "next/link";
import { useState } from "react";
import { amount, fmt, money, rpc, supabase, when } from "@/lib/supabase";
import { giveableRoles, ROLE_LABEL, useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Modal, useAsync } from "@/components/ui";

export type U = {
  id: string; public_id: number; username: string; email: string | null; phone: string | null; role: string; coins: number; diamonds: number;
  lifetime_usd: number; wealth_level: number; verified: boolean; banned_until: string | null; deleted_at: string | null; created_at: string; archived_at?: string | null; is_owner?: boolean;
};

type Account = Pick<U, "id" | "public_id" | "username" | "email" | "phone"> & { bio?: string; country?: string | null };

async function help(body: Record<string, unknown>) {
  const { error } = await supabase.functions.invoke("account-help", { body });
  if (error) throw new Error((await error.context?.json?.().catch(() => null))?.error ?? error.message);
}

/** Super Admin only: password, sign-in email and phone, name, bio, country, delete. */
export function AccountCard({ u, onDone, full }: { u: Account; onDone: () => void; full?: boolean }) {
  const run = useRun();
  const [pw, setPw] = useState("");
  const [f, setF] = useState({ username: u.username, bio: u.bio ?? "", country: u.country ?? "", email: u.email ?? "", phone: u.phone ?? "" });
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => setF({ ...f, [k]: e.target.value });
  return (
    <div className="card" style={{ borderColor: "#6b4a12" }}>
      <h3 className="mb">👑 Owner only: login & account</h3>
      <p className="muted sm" style={{ marginTop: 0 }}>Signs in with <b>{u.email ?? "—"}</b> or <b>{u.phone ?? "—"}</b>. Old passwords can't be seen by anyone. Set a new one here and tell the person.</p>
      <div className="row">
        <input type="text" placeholder="New password (8+ characters)" value={pw} onChange={(e) => setPw(e.target.value)} style={{ flex: 1 }} />
        <button className="gold sm" disabled={pw.length < 8} onClick={() => run(async () => { await help({ action: "owner_password", user_id: u.id, password: pw }); setPw(""); }, "New password set. Tell the person")}>Set password</button>
      </div>
      {full && (
        <div className="form" style={{ marginTop: 12 }}>
          <Field label="Name"><input value={f.username} maxLength={20} onChange={set("username")} /></Field>
          <Field label="Bio"><input value={f.bio} maxLength={120} onChange={set("bio")} /></Field>
          <Field label="Country code"><input value={f.country} maxLength={5} placeholder="BD" onChange={set("country")} /></Field>
          <Field label="Sign-in email"><input type="email" value={f.email} onChange={set("email")} /></Field>
          <Field label="Phone" hint="With country code, e.g. +8801712345678"><input value={f.phone} onChange={set("phone")} /></Field>
          <div className="row end">
            <button className="sm" onClick={() => run(async () => {
              await help({ action: "owner_edit", user_id: u.id, ...f });
              onDone();
            }, "Saved")}>Save changes</button>
          </div>
        </div>
      )}
      <div className="row end" style={{ marginTop: 10 }}>
        <button className="red sm" onClick={() => run(async () => {
          if (!confirm(`Delete ${u.username}'s account (ID ${u.public_id})? They will be signed out and can never sign in again. Their coin history is kept for your records.`)) return;
          const reason = prompt("Reason (kept in the log)") ?? "";
          await help({ action: "owner_delete", user_id: u.id, reason });
          onDone();
        }, "Account deleted")}>Delete account</button>
      </div>
    </div>
  );
}

function Frame({ inline, title, onClose, children }: { inline?: boolean; title: string; onClose: () => void; children: React.ReactNode }) {
  return inline ? <div className="mb">{children}</div> : <Modal title={title} onClose={onClose} wide>{children}</Modal>;
}

function status(u: U) {
  if (u.deleted_at) return <Badge tone="dim">Deleted</Badge>;
  if (u.banned_until && new Date(u.banned_until) > new Date()) return <Badge tone="red">Banned</Badge>;
  return <Badge tone="green">Active</Badge>;
}

export function UserActions({ u, onClose, inline }: { u: U; onClose: () => void; inline?: boolean }) {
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
  const tx = useAsync(async () => {
    const { data } = await supabase.from("transactions").select("id, kind, coins, diamonds, ref, created_at").eq("user_id", u.id).order("id", { ascending: false }).limit(30);
    return data ?? [];
  });

  return (
    <Frame inline={inline} title={`${u.username} · ${u.public_id}`} onClose={onClose}>
      {!inline && <div className="row end mb"><Link href={`/users/view/?id=${u.id}`}><button className="sm ghost">Open full profile & activity →</button></Link></div>}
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
          {!inline && me?.is_owner && <AccountCard u={u} onDone={onClose} />}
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
    </Frame>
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

"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { giveableRoles, ROLE_LABEL, useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type S = { id: string; public_id: number; username: string; role: string; created_at: string };

const WHAT: Record<string, string> = {
  admin: "Runs the whole app: users, rooms, games, settings and money approvals. Only the owner (Super Admin) makes admins, creates coins and changes passwords.",
  superintendent: "Superintendent: makes and removes BD, moderators, agents and hosts. Sees finance. Cannot change settings or create coins.",
  bd: "Business development: all moderator powers, plus brings in new hosts and agents. Can make a user a host. Sees their own team and its recharges on the BD team page.",
  moderator: "Rooms, reports, bans/mutes and reels for people below them. No money pages, no ID photos, phone numbers hidden.",
  agent: "Coin seller: their coin store, top-up orders and transfers to users.",
  host: "Verified room host (no console access).",
};
const TONE: Record<string, "gold" | "green" | "red" | "dim" | ""> = { admin: "gold", superintendent: "red", bd: "green", moderator: "", agent: "green", host: "dim" };

export default function Staff() {
  const me = useMe();
  const run = useRun();
  const staff = useAsync(() => rpc<S[]>("admin_staff"));
  const [id, setId] = useState("");
  const [role, setRole] = useState("");
  const roles = giveableRoles(me, "user").filter((r) => r !== "user");
  const canManage = roles.length > 0;
  const add = async () => {
    const u = await rpc<{ id: string; username: string } | null>("find_user", { p_public: Number(id) });
    if (!u) throw new Error("No user with that ID");
    const r = role || roles[0];
    if (!confirm(`Make ${u.username} a ${ROLE_LABEL[r] ?? r}?`)) return;
    await rpc("admin_set_role", { p_user: u.id, p_role: role || roles[0] });
    setId("");
    staff.reload();
  };
  const remove = async (s: S) => {
    if (!confirm(`Remove ${s.username}'s ${s.role} role? They become a normal user.`)) return;
    await rpc("admin_set_role", { p_user: s.id, p_role: "user" });
    staff.reload();
  };
  const list = staff.data ?? [];
  return (
    <Page title="Staff & roles" sub="Super Admin (owner) > Admin > Superintendent > BD > Moderator > Agent > Host > User. Everyone can only give roles, bans and frames to people below their own level. Each role shows its own badge on the profile.">
      <div className="grid g2 mb">
        {Object.entries(WHAT).map(([r, d]) => (
          <div key={r} className="card"><Badge tone={TONE[r]}>{ROLE_LABEL[r] ?? r}</Badge><p className="muted sm" style={{ marginBottom: 0 }}>{d}</p>
            <b>{list.filter((s) => s.role === r).length}</b> <span className="muted sm">people</span></div>
        ))}
      </div>
      {canManage && (
        <div className="card mb">
          <h3 className="mb">Add staff</h3>
          <div className="row">
            <input type="number" placeholder="User ID, e.g. 10019" value={id} onChange={(e) => setId(e.target.value)} style={{ flex: 1 }} />
            <select value={role || roles[0]} onChange={(e) => setRole(e.target.value)}>{roles.map((r) => <option key={r} value={r}>{ROLE_LABEL[r] ?? r}</option>)}</select>
            <button className="gold" onClick={() => run(add, "Role given")}>Give role</button>
          </div>
        </div>
      )}
      {staff.loading ? <Loading err={staff.err} /> : !list.length ? <Empty /> : (
        <div className="card tw">
          <table>
            <thead><tr><th>Name</th><th>ID</th><th>Role</th><th>Member since</th><th /></tr></thead>
            <tbody>{list.map((s) => {
              const removable = s.id !== me?.id && giveableRoles(me, s.role).includes("user") && s.role !== "user";
              return (
                <tr key={s.id}>
                  <td><b>{s.username}</b></td><td>{s.public_id}</td><td><Badge tone={TONE[s.role]}>{ROLE_LABEL[s.role] ?? s.role}</Badge></td><td className="sm">{when(s.created_at)}</td>
                  <td className="act">{removable && <button className="sm ghost" onClick={() => run(() => remove(s), "Role removed")}>Remove role</button>}</td>
                </tr>
              );
            })}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

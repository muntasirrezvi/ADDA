"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type S = { id: string; public_id: number; username: string; role: string; created_at: string };

const WHAT: Record<string, string> = {
  admin: "Everything, including settings and creating coins.",
  superintendent: "Manages moderators and agents. Sees finance and management. Cannot change settings or create coins.",
  moderator: "Management only: users, bans, rooms, homepage, reports, reels, verifications. No money pages.",
  agent: "Finance only: their coin store, top-up orders and transfers to users.",
  host: "Verified room host (no console access).",
};
const TONE: Record<string, "gold" | "green" | "red" | "dim" | ""> = { admin: "gold", superintendent: "red", moderator: "", agent: "green", host: "dim" };

export default function Staff() {
  const me = useMe();
  const run = useRun();
  const staff = useAsync(() => rpc<S[]>("admin_staff"));
  const [id, setId] = useState("");
  const [role, setRole] = useState("moderator");
  const admin = me?.role === "admin";
  const canManage = admin || me?.role === "superintendent";
  const owner = !!me?.is_owner;
  // only the owner makes or removes admins
  const roles = admin ? ["moderator", "agent", "host", "superintendent", ...(owner ? ["admin"] : [])] : ["moderator", "agent", "host"];
  const add = async () => {
    const u = await rpc<{ id: string; username: string } | null>("find_user", { p_public: Number(id) });
    if (!u) throw new Error("No user with that ID");
    if (!confirm(`Make ${u.username} a ${role}?`)) return;
    await rpc("admin_set_role", { p_user: u.id, p_role: role });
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
    <Page title="Staff & roles" sub="Who runs Adda. The owner is above everyone and is the only one who can make or remove admins. Admins can do everything else; superintendents manage moderators and agents.">
      <div className="grid g2 mb">
        {Object.entries(WHAT).map(([r, d]) => (
          <div key={r} className="card"><Badge tone={TONE[r]}>{r}</Badge><p className="muted sm" style={{ marginBottom: 0 }}>{d}</p>
            <b>{list.filter((s) => s.role === r).length}</b> <span className="muted sm">people</span></div>
        ))}
      </div>
      {canManage && (
        <div className="card mb">
          <h3 className="mb">Add staff</h3>
          <div className="row">
            <input type="number" placeholder="User ID, e.g. 10019" value={id} onChange={(e) => setId(e.target.value)} style={{ flex: 1 }} />
            <select value={role} onChange={(e) => setRole(e.target.value)}>{roles.map((r) => <option key={r}>{r}</option>)}</select>
            <button className="gold" onClick={() => run(add, "Role given")}>Give role</button>
          </div>
        </div>
      )}
      {staff.loading ? <Loading err={staff.err} /> : !list.length ? <Empty /> : (
        <div className="card tw">
          <table>
            <thead><tr><th>Name</th><th>ID</th><th>Role</th><th>Member since</th><th /></tr></thead>
            <tbody>{list.map((s) => {
              const removable = s.id !== me?.id && (s.role === "admin" ? owner : admin || ["moderator", "agent", "host"].includes(s.role)) && canManage;
              return (
                <tr key={s.id}>
                  <td><b>{s.username}</b></td><td>{s.public_id}</td><td><Badge tone={TONE[s.role]}>{s.role}</Badge></td><td className="sm">{when(s.created_at)}</td>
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

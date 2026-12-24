"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { giveableRoles, ROLE_LABEL, roleKey } from "@/components/roles";
import { face, RoleBadge, useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

type S = { id: string; public_id: number; username: string; role: string; created_at: string; avatar_url: string | null };
const LEVELS = [["superadmin"], ["admin"], ["superintendent"], ["bd", "moderator"], ["agent", "host"]];
const GETS: [string, string][] = [["bd", "BD dashboard + Moderator panel"], ["moderator", "Moderator panel"], ["agent", "Agent desk"], ["host", "Host center"], ["superintendent", "Staff console (Superintendent view)"], ["admin", "Staff console (Admin view)"]];

export default function Staff() {
  const me = useMe()!;
  const run = useRun();
  const ask = useAsk();
  const k = roleKey(me);
  const staff = useAsync(() => rpc<S[]>("admin_staff"));
  const [id, setId] = useState("");
  const [role, setRole] = useState("");
  const roles = giveableRoles(me, "user").filter((r) => r !== "user");
  const list = staff.data ?? [];
  // the owner is an admin with the owner flag; the list does not say which, so the top box is counted as one
  const count = (r: string) => (r === "superadmin" ? 1 : r === "admin" ? Math.max(0, list.filter((s) => s.role === "admin").length - 1) : list.filter((s) => s.role === r).length);

  const add = () => run(async () => {
    const u = await rpc<{ id: string; username: string } | null>("find_user", { p_public: Number(id) });
    if (!u) throw new Error("No user with that ID");
    const r = role || roles[0];
    ask(`Make ${u.username} ${ROLE_LABEL[r] ?? r}?`, "They get the badge and only that dashboard.", "shieldfam", () => run(async () => {
      await rpc("admin_set_role", { p_user: u.id, p_role: r }); setId(""); staff.reload();
    }, `Official ${ROLE_LABEL[r] ?? r} added`));
  });
  const remove = (s: S) => ask(`Remove ${s.username}'s role?`, "They become a normal user.", "warn", () => run(async () => { await rpc("admin_set_role", { p_user: s.id, p_role: "user" }); staff.reload(); }, "Role removed"));

  if (staff.loading || staff.err) return <Loading err={staff.err} />;
  return (
    <div>
      <div className="g2e" style={{ marginTop: 0 }}>
        <div className="card">
          <h3>Team structure</h3>
          <div className="tree">{LEVELS.map((l, i) => (
            <div key={l[0]} style={{ display: "contents" }}>
              {i > 0 && <div className="arrow">▼</div>}
              <div className="lv">{l.map((r) => (
                <div key={r} className={"node" + (r === k ? " me" : "")}>
                  <RoleBadge role={r} plain />
                  <b>{count(r)} {count(r) === 1 ? "person" : "people"}</b>
                  <small>{r === k ? "You" : roles.includes(r) ? "You can assign" : "—"}</small>
                </div>
              ))}</div>
            </div>
          ))}</div>
        </div>
        <div className="card">
          <h3>Recruit someone</h3>
          {roles.length ? (
            <>
              <label className="l">User ID</label><div className="inp"><input inputMode="numeric" placeholder="e.g. 100246" value={id} onChange={(e) => setId(e.target.value)} /></div>
              <label className="l">Role</label><div className="inp"><select value={role || roles[0]} onChange={(e) => setRole(e.target.value)}>{roles.map((r) => <option key={r} value={r}>{ROLE_LABEL[r] ?? r}</option>)}</select></div>
              <button type="button" className="btn gold" style={{ width: "100%", height: 46, marginTop: 16 }} onClick={add}>Give role and badge</button>
              <div className="list" style={{ marginTop: 14 }}>{GETS.filter(([r]) => roles.includes(r)).map(([r, d]) => <div key={r}><RoleBadge role={r} /><div className="t"><small>Gets: {d}. Nothing more.</small></div></div>)}</div>
            </>
          ) : <div className="muted">Your role cannot give roles to others.</div>}
        </div>
      </div>
      <div className="card" style={{ marginTop: 14 }}>
        <h3>Team <small>{list.length} people</small></h3>
        <div className="tw"><table className="tbl">
          <thead><tr><th>Person</th><th>Role</th><th>Member since</th><th>Action</th></tr></thead>
          <tbody>{list.map((s, i) => {
            const removable = s.id !== me.id && s.role !== "user" && giveableRoles(me, s.role).includes("user");
            return (
              <tr key={s.id} style={{ ["--i" as string]: i }}>
                <td><div className="who"><img src={face(s)} alt="" /><div><b>{s.username}</b><small>ID {s.public_id}</small></div></div></td>
                <td><RoleBadge role={s.id === me.id && k === "superadmin" ? "superadmin" : s.role} /></td>
                <td>{when(s.created_at)}</td>
                <td>{removable ? <button type="button" className="btn ghost" onClick={() => remove(s)}>Remove role</button> : "—"}</td>
              </tr>
            );
          })}</tbody>
        </table></div>
      </div>
    </div>
  );
}

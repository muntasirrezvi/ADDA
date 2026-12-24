"use client";
import { supabase, when } from "@/lib/supabase";
import { ROLE_LABEL } from "@/components/roles";
import { A } from "@/lib/art";
import { Loading, useAsync } from "@/components/ui";

export default function Audit() {
  const { data, loading, err } = useAsync(async () => {
    const { data, error } = await supabase.from("audit_log").select("*").order("id", { ascending: false }).limit(300);
    if (error) throw error;
    const ids = [...new Set(data.map((r) => r.actor_id).filter(Boolean))];
    const { data: names } = ids.length ? await supabase.from("profiles").select("id, username, role, is_owner").in("id", ids) : { data: [] };
    const nm = Object.fromEntries((names ?? []).map((n) => [n.id, `${n.username} · ${n.is_owner ? "Super Admin" : ROLE_LABEL[n.role] ?? n.role}`]));
    return data.map((r) => ({ ...r, actor: nm[r.actor_id] ?? "System" }));
  });
  const words = (m: Record<string, unknown> | null) => Object.entries(m ?? {}).filter(([, v]) => v !== null && v !== "").map(([k, v]) => `${k}: ${typeof v === "object" ? JSON.stringify(v) : v}`).join(" · ");
  return (
    <div className="card">
      <h3>Every staff action, saved</h3>
      {loading || err ? <Loading err={err} /> : !data?.length ? <div className="empty"><img src={A.receipt} alt="" />Nothing yet</div> : (
        <div className="tw"><table className="tbl">
          <thead><tr><th>When</th><th>Who</th><th>Action</th><th>Details</th></tr></thead>
          <tbody>{data.map((r, i) => <tr key={r.id} style={{ ["--i" as string]: Math.min(i, 15) }}><td>{when(r.created_at)}</td><td><b>{r.actor}</b></td><td style={{ textTransform: "capitalize" }}>{r.action.replace(/_/g, " ")}</td><td style={{ color: "var(--mute)", overflowWrap: "anywhere" }}>{words(r.meta)}</td></tr>)}</tbody>
        </table></div>
      )}
    </div>
  );
}

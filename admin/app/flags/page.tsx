"use client";
import { useState } from "react";
import Link from "next/link";
import { exact, rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type F = {
  id: number; kind: string; reasons: string[]; status: string; frozen_bdt: number; created_at: string; detail: Record<string, unknown>;
  user: { id: string; username: string; public_id: number }; other: { id: string | null; username: string | null; public_id: number | null };
};
const WHY: Record<string, string> = {
  same_device: "Sender and host used the same phone",
  referral_link: "One invited the other",
  staff_sender: "Sender is staff (agent / moderator / admin)",
  agency_owner_sender: "Sender owns the host's agency",
  new_sender: "Sender's account is only a few days old",
  pair_daily_high: "Too much from one sender to this host in one day",
  payment_refunded: "A payment was refunded",
};

export default function Flags() {
  const run = useRun();
  const [status, setStatus] = useState("open");
  const { data, loading, err, reload } = useAsync(() => rpc<F[]>("admin_flags", { p_status: status }), [status]);
  const resolve = (f: F, confirm: boolean) => {
    const note = prompt(confirm ? "Fraud: the frozen earnings are cancelled and the host is suspended. Note:" : "Looks fine: the frozen earnings go back to their normal 14-day hold. Note:");
    if (note === null) return;
    run(async () => { await rpc("admin_flag_resolve", { p_id: f.id, p_confirm: confirm, p_note: note }); reload(); }, confirm ? "Marked as fraud" : "Cleared");
  };
  return (
    <Page title="Review flags" sub="Gifts that look like self-gifting or abuse are frozen here. The host cannot withdraw while a flag is open. Check the sender, then clear it or mark it as fraud.">
      <div className="tabs">{["open", "cleared", "confirmed"].map((s) => <button key={s} className={"sm" + (s === status ? " on" : "")} onClick={() => setStatus(s)}>{s}</button>)}</div>
      {loading || err ? <Loading err={err} /> : !data?.length ? <Empty>No flags</Empty> : (
        <div className="card tw"><table>
          <thead><tr><th>When</th><th>Host / buyer</th><th>Sender</th><th>Why</th><th>Frozen</th><th /></tr></thead>
          <tbody>{data.map((f) => (
            <tr key={f.id}>
              <td className="sm">{when(f.created_at)}</td>
              <td><Link href={`/users/view/?id=${f.user.id}`}><b style={{ color: "var(--gold)" }}>{f.user.username}</b></Link> <span className="muted sm">{f.user.public_id}</span></td>
              <td>{f.other.id ? <><Link href={`/users/view/?id=${f.other.id}`}>{f.other.username}</Link> <span className="muted sm">{f.other.public_id}</span></> : <span className="muted">—</span>}</td>
              <td className="sm">{f.reasons.map((r) => <div key={r}><Badge tone="red">{WHY[r] ?? r}</Badge></div>)}</td>
              <td>৳{exact(f.frozen_bdt)}</td>
              <td className="act">{f.status === "open" && <>
                <button className="sm" onClick={() => resolve(f, false)}>Looks fine</button>
                <button className="sm ghost danger" onClick={() => resolve(f, true)}>Fraud</button></>}</td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
    </Page>
  );
}

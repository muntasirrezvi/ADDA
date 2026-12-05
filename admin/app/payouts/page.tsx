"use client";
import { useState } from "react";
import Link from "next/link";
import { fmt, money, rpc, supabase, when, exact } from "@/lib/supabase";
import { isFinance, useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Modal, Page, useAsync } from "@/components/ui";

type P = {
  id: number; user_id: string; diamonds: number; amount_usd: number; amount_bdt: number | null; fee_usd: number; method: string; account: string;
  holder_name: string | null; note: string | null; paid_ref: string | null; status: string; created_at: string; processed_at: string | null;
  agency_bdt: number; user: { username: string; public_id: number; verified: boolean } | null;
};
type Summary = {
  week_start: string; pool_bdt: number; used_bdt: number; left_bdt: number; open_flags: number; pending_hosts: number;
  revenue_last_week: { stock_bdt: number; store_bdt: number; refunds_bdt: number; net_bdt: number };
  pending: { id: number; open_flags: number; top_senders: { username: string; public_id: number; bdt: number }[] | null }[];
  agencies_due: { agency_id: number; name: string; bdt: number }[];
};
const METHOD: Record<string, string> = { bkash: "bKash", nagad: "Nagad", rocket: "Rocket", bank: "Bank", payoneer: "Payoneer" };
const tk = (n: number | null | undefined) => `৳${exact(Math.round(Number(n ?? 0)))}`;

export default function Payouts() {
  const me = useMe();
  const finance = isFinance(me?.role);
  const [status, setStatus] = useState("pending");
  const [act, setAct] = useState<{ p: P; to: string } | null>(null);
  const sum = useAsync(() => rpc<Summary>("admin_payout_summary"));
  const { data, loading, err, reload } = useAsync(async () => {
    const { data, error } = await supabase.from("payouts").select("*, user:profiles!payouts_user_id_fkey(username, public_id, verified)").eq("status", status).order("id", { ascending: status === "pending" }).limit(200);
    if (error) throw error;
    return data as unknown as P[];
  }, [status]);
  const extra = (id: number) => sum.data?.pending.find((x) => x.id === id);
  const total = (data ?? []).reduce((a, p) => a + Number(p.amount_bdt ?? 0), 0);
  const s = sum.data;
  return (
    <Page title="Withdrawals" sub="Hosts cash out the paid part of their gifts. Each week you can approve up to the payout pool: a share of LAST week's real income (agent stock bought from the owner + store payments). Send the money yourself, then mark it paid with the transaction ID. Rejecting returns the diamonds.">
      {s && (
        <div className="grid g2 mb">
          <div className="card form">
            <span className="lbl">This week&apos;s payout pool</span>
            <div style={{ fontSize: 28, fontFamily: "Bodoni Moda, serif", color: "var(--gold)" }}>{tk(s.left_bdt)} left</div>
            <small className="muted">{tk(s.used_bdt)} used of {tk(s.pool_bdt)} · week from {new Date(s.week_start).toLocaleDateString()}</small>
            <small className="muted">Last week&apos;s income {tk(s.revenue_last_week.net_bdt)} = agent stock {tk(s.revenue_last_week.stock_bdt)} + store {tk(s.revenue_last_week.store_bdt)} − refunds {tk(s.revenue_last_week.refunds_bdt)}</small>
          </div>
          <div className="card form">
            <span className="lbl">Needs attention</span>
            <div className="row" style={{ gap: 18 }}>
              <Link href="/flags/"><div><span className="lbl">Review flags</span><div style={{ fontSize: 22, color: s.open_flags ? "var(--red, #e66)" : undefined }}>{s.open_flags}</div></div></Link>
              <Link href="/hosts/"><div><span className="lbl">Host applications</span><div style={{ fontSize: 22 }}>{s.pending_hosts}</div></div></Link>
            </div>
            {s.agencies_due.length > 0 && <small className="muted">Agency commission to pay this week: {s.agencies_due.map((a) => `${a.name} ${tk(a.bdt)}`).join(", ")}</small>}
          </div>
        </div>
      )}
      <div className="tabs">{["pending", "approved", "paid", "rejected"].map((x) => <button key={x} className={"sm" + (x === status ? " on" : "")} onClick={() => setStatus(x)}>{x}</button>)}</div>
      {data && data.length > 0 && <p className="muted mb">{data.length} requests · {tk(total)} total</p>}
      {loading || err ? <Loading err={err} /> : !data?.length ? <Empty /> : (
        <div className="card tw"><table>
          <thead><tr><th>Requested</th><th>Host</th><th>Pay</th><th>Send to</th><th>Top senders</th><th>Status</th><th /></tr></thead>
          <tbody>{data.map((p) => {
            const x = extra(p.id);
            return (
              <tr key={p.id}>
                <td className="sm">{when(p.created_at)}</td>
                <td><Link href={`/users/view/?id=${p.user_id}`}><b style={{ color: "var(--gold)" }}>{p.user?.username}</b></Link> <span className="muted sm">{p.user?.public_id}</span>
                  {x && x.open_flags > 0 && <Badge tone="red">{x.open_flags} flag</Badge>}</td>
                <td><b>{p.amount_bdt != null ? tk(p.amount_bdt) : money(p.amount_usd)}</b><small className="muted">{fmt(p.diamonds)} diamonds{p.agency_bdt > 0 ? ` · agency ${tk(p.agency_bdt)}` : ""}</small></td>
                <td className="sm"><b>{METHOD[p.method] ?? p.method}</b> {p.account}{p.holder_name && <small className="muted">{p.holder_name}</small>}</td>
                <td className="sm">{x?.top_senders?.length ? x.top_senders.map((t) => <div key={t.public_id}>{t.username} <span className="muted">{tk(t.bdt)}</span></div>) : <span className="muted">—</span>}</td>
                <td><Badge tone={p.status === "paid" ? "green" : p.status === "rejected" ? "red" : ""}>{p.status}</Badge>{p.paid_ref && <small className="muted">ref {p.paid_ref}</small>}{p.note && <small className="muted">{p.note}</small>}</td>
                <td className="act">{finance && ["pending", "approved"].includes(p.status) && <>
                  {p.status === "pending" && <button className="sm" onClick={() => setAct({ p, to: "approved" })}>Approve</button>}
                  <button className="sm green" onClick={() => setAct({ p, to: "paid" })}>Mark paid</button>
                  <button className="sm ghost danger" onClick={() => setAct({ p, to: "rejected" })}>Reject</button></>}</td>
              </tr>
            );
          })}</tbody>
        </table></div>
      )}
      {act && <ActModal p={act.p} to={act.to} onClose={() => { setAct(null); reload(); sum.reload(); }} />}
    </Page>
  );
}

function ActModal({ p, to, onClose }: { p: P; to: string; onClose: () => void }) {
  const run = useRun();
  const [ref, setRef] = useState("");
  const [note, setNote] = useState("");
  const label = to === "paid" ? "Mark as paid" : to === "rejected" ? "Reject and return diamonds" : "Approve";
  return (
    <Modal title={`${label} · ${p.user?.username}`} onClose={onClose}>
      <div className="form">
        <p><b>{p.amount_bdt != null ? tk(p.amount_bdt) : money(p.amount_usd)}</b> to {METHOD[p.method] ?? p.method} <b>{p.account}</b>{p.holder_name ? ` (${p.holder_name})` : ""}</p>
        {to !== "rejected" && <small className="muted">Approving takes the money out of this week&apos;s pool. Amounts above the owner limit can only be approved by the owner.</small>}
        {to === "paid" && <Field label="Transaction ID" hint="The bKash/Nagad/bank reference. The host sees it in their history."><input value={ref} onChange={(e) => setRef(e.target.value)} /></Field>}
        <Field label={to === "rejected" ? "Reason (shown to the host)" : "Note (optional)"}><input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
        <div className="row end">
          <button className="ghost" onClick={onClose}>Cancel</button>
          <button className={to === "rejected" ? "red" : "gold"} onClick={() => run(async () => { await rpc("admin_update_payout", { p_id: p.id, p_status: to, p_note: note, p_ref: ref }); onClose(); }, "Saved")}>{label}</button>
        </div>
      </div>
    </Modal>
  );
}

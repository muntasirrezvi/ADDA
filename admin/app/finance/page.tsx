"use client";
// This week: what came in, and who is to be paid by hand.
import Link from "next/link";
import { rpc, supabase } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A, type ArtKey } from "@/lib/art";
import { face, LockTag, taka, useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

type Pay = { id: number; user_id: string; amount_bdt: number | null; status: string; method: string; account: string; user: { username: string; public_id: number; avatar_url: string | null; avatar_preset: number | null } | null };
type Ref = { referrer_id: string; username: string; public_id: number; verified: boolean; pending: number };
type Row = { key: string; name: string; sub: string; avatar: string; type: string; basis: string; bdt: number; pay: () => Promise<unknown> | null };

export default function Finance() {
  const me = useMe()!;
  const run = useRun();
  const ask = useAsk();
  const canPay = roleKey(me) !== "superintendent";
  const data = useAsync(async () => {
    const [o, p, r] = await Promise.all([
      rpc<{ days: { bdt: number }[] | null }>("admin_overview"),
      supabase.from("payouts").select("id, user_id, amount_bdt, status, method, account, user:profiles!payouts_user_id_fkey(username, public_id, avatar_url, avatar_preset)").in("status", ["pending", "approved"]).order("id").limit(100),
      rpc<Ref[]>("admin_referrals"),
    ]);
    if (p.error) throw p.error;
    const ids = (r ?? []).map((x) => x.referrer_id);
    const { data: who } = ids.length ? await supabase.from("profiles").select("id, role").in("id", ids) : { data: [] };
    const roles = Object.fromEntries((who ?? []).map((x) => [x.id, x.role])) as Record<string, string>;
    return { days: o.days ?? [], payouts: p.data as unknown as Pay[], refs: r ?? [], roles };
  });
  if (data.loading || data.err || !data.data) return <Loading err={data.err} />;
  const { days, payouts, refs, roles } = data.data;

  const rows: Row[] = [
    ...payouts.map((p): Row => ({
      key: "p" + p.id, name: p.user?.username ?? "—", sub: "ID " + (p.user?.public_id ?? ""), avatar: face(p.user ?? { id: p.user_id }), type: "Host",
      basis: `${p.method} · ${p.account}`, bdt: Number(p.amount_bdt ?? 0),
      pay: () => { const ref = prompt("Transaction ID of the payment you sent"); return ref ? rpc("admin_update_payout", { p_id: p.id, p_status: "paid", p_note: "", p_ref: ref }) : null; },
    })),
    ...refs.filter((r) => Number(r.pending) > 0).map((r): Row => ({
      key: "r" + r.referrer_id, name: r.username, sub: "ID " + r.public_id, avatar: face({ id: r.referrer_id }), type: roles[r.referrer_id] === "bd" ? "BD" : roles[r.referrer_id] === "moderator" ? "Moderator" : "Referral",
      basis: r.verified ? "10% of their users' top-ups" : "ID check needed before paying", bdt: Number(r.pending),
      pay: () => { const note = prompt("Note (for example the bKash TrxID)"); return note === null ? null : rpc("admin_referral_pay", { p_referrer: r.referrer_id, p_note: note }); },
    })),
  ];
  const sum = (t: string) => rows.filter((r) => r.type === t).reduce((a, r) => a + r.bdt, 0);
  const kpis: [string, string, ArtKey][] = [["THIS WEEK REVENUE", taka(days.slice(-7).reduce((a, d) => a + Number(d.bdt), 0)), "cash"], ["HOST PAYOUTS", taka(sum("Host")), "starmedal"], ["REFERRAL + MODERATOR", taka(sum("Referral") + sum("Moderator")), "handshake"], ["BD 10%", taka(sum("BD")), "target"]];
  const paid = (r: Row) => ask(`Mark ${taka(r.bdt)} as paid?`, `Send the money to ${r.name} first. This is saved in the audit log.`, "cash", () => {
    const job = r.pay();
    if (job) run(async () => { await job; data.reload(); }, "Marked as paid");
  });

  return (
    <div>
      <div className="kpis">{kpis.map(([l, v, art], i) => <div key={l} className="card kpi tilt" style={{ ["--i" as string]: i }}><img src={A[art]} alt="" /><small>{l}</small><b>{v}</b></div>)}</div>
      <div className="card" style={{ marginTop: 14 }}>
        <h3>Weekly payouts · paid by hand in taka <small>{rows.length} waiting</small></h3>
        {!rows.length ? <div className="empty"><img src={A.cash} alt="" />Nobody is waiting to be paid</div> : (
          <div className="tw"><table className="tbl">
            <thead><tr><th>Person</th><th>Type</th><th>Based on</th><th>Amount</th><th>Status</th><th>Action</th></tr></thead>
            <tbody>{rows.map((r, i) => (
              <tr key={r.key} style={{ ["--i" as string]: i }}>
                <td><div className="who"><img src={r.avatar} alt="" /><div><b>{r.name}</b><small>{r.sub}</small></div></div></td>
                <td>{r.type}</td><td style={{ color: "var(--mute)" }}>{r.basis}</td>
                <td><b style={{ color: "#7ff0cf" }}>{taka(r.bdt)}</b></td>
                <td><span className="chip wait">Pending</span></td>
                <td>{canPay ? <button type="button" className="btn gold" onClick={() => paid(r)}>Mark paid</button> : <LockTag>View only</LockTag>}</td>
              </tr>
            ))}</tbody>
          </table></div>
        )}
        <small className="muted">Coins can never be withdrawn. Only hosts, referrers, BDs and agents are paid, by the team, outside the app. Weekly and host salary have their own pages: <Link href="/salary/">Weekly salary</Link>, <Link href="/host-salary/">Host salary</Link>.</small>
      </div>
    </div>
  );
}

"use client";
import { rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Empty, Loading, Page, useAsync } from "@/components/ui";

type R = { referrer_id: string; username: string; public_id: number; phone: string | null; joined: number; pending: number; paid: number; sales: number; last: string };
const tk = (n: number) => "৳" + Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 });

export default function Referrals() {
  const run = useRun();
  const list = useAsync(() => rpc<R[]>("admin_referrals"));
  const rows = list.data ?? [];
  const owed = rows.reduce((a, r) => a + Number(r.pending), 0);
  const paid = rows.reduce((a, r) => a + Number(r.paid), 0);
  const pay = async (r: R) => {
    const note = prompt(`Mark ${tk(r.pending)} as paid to ${r.username}? Add a note (e.g. bKash TrxID):`, "");
    if (note === null) return;
    await rpc("admin_referral_pay", { p_referrer: r.referrer_id, p_note: note });
    list.reload();
  };
  return (
    <Page title="Referrals" sub="People who invited buyers earn 10% of what their friends paid, in taka. Pay them by hand (bKash, Nagad…), then mark it paid here — every purchase and payment is kept.">
      <div className="grid g2 mb">
        <div className="card"><span className="muted sm">To pay now</span><h2>{tk(owed)}</h2></div>
        <div className="card"><span className="muted sm">Paid so far</span><h2>{tk(paid)}</h2></div>
        <div className="card"><span className="muted sm">Sales from referrals</span><h2>{tk(rows.reduce((a, r) => a + Number(r.sales), 0))}</h2></div>
      </div>
      {list.loading ? <Loading err={list.err} /> : !rows.length ? <Empty>No referral commissions yet</Empty> : (
        <div className="card tw">
          <table>
            <thead><tr><th>Referrer</th><th>ID</th><th>Phone</th><th>Friends</th><th>Friends bought</th><th>To pay</th><th>Paid</th><th>Last purchase</th><th /></tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={r.referrer_id}>
                <td><b>{r.username}</b></td><td>{r.public_id}</td><td className="sm">{r.phone ?? "—"}</td><td>{r.joined}</td><td>{tk(r.sales)}</td>
                <td style={{ color: Number(r.pending) > 0 ? "#f2c46b" : undefined }}><b>{tk(r.pending)}</b></td><td>{tk(r.paid)}</td><td className="sm">{when(r.last)}</td>
                <td className="act">{Number(r.pending) > 0 && <button className="gold sm" onClick={() => run(() => pay(r), "Marked as paid")}>Mark paid</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

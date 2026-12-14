"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { useRun, useToast } from "@/components/Shell";
import { Empty, Loading, Page, useAsync } from "@/components/ui";

type R = { referrer_id: string; username: string; public_id: number; verified: boolean; phone: string | null; joined: number; pending: number; paid: number; sales: number; last: string };
const tk = (n: number) => "৳" + Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 });

export default function Referrals() {
  const run = useRun();
  const toast = useToast();
  const list = useAsync(() => rpc<R[]>("admin_referrals"));
  const rows = list.data ?? [];
  const owed = rows.reduce((a, r) => a + Number(r.pending), 0);
  const paid = rows.reduce((a, r) => a + Number(r.paid), 0);
  const pay = async (r: R) => {
    const note = prompt(`Mark ${tk(r.pending)} as paid to ${r.username}? Add a note (e.g. bKash TrxID):`, "");
    if (note === null) return;
    const res = await rpc<number>("admin_referral_pay", { p_referrer: r.referrer_id, p_note: note });
    toast(Number(res) < 0 ? "Sent to the owner for approval" : "Marked as paid");
    list.reload();
  };
  return (
    <Page title="Referrals" sub="People who invited buyers earn 10% of what their friends paid, in taka, plus a monthly bonus (below). Nothing is withdrawn in the app. Pay them by hand (bKash, Nagad…), then mark it paid here — every purchase and payment is kept. Only people with a checked ID can be paid; nobody can pay themselves or their own invited friends, and big payments by a superintendent wait for the owner.">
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
                <td><b>{r.username}</b> {r.verified ? <span className="sm" style={{ color: "#6fd08c" }}>✓ ID</span> : <span className="sm" style={{ color: "#e85a4a" }}>no ID</span>}</td><td>{r.public_id}</td><td className="sm">{r.phone ?? "—"}</td><td>{r.joined}</td><td>{tk(r.sales)}</td>
                <td style={{ color: Number(r.pending) > 0 ? "#f2c46b" : undefined }}><b>{tk(r.pending)}</b></td><td>{tk(r.paid)}</td><td className="sm">{when(r.last)}</td>
                <td className="act">{Number(r.pending) > 0 && r.verified && <button className="gold sm" onClick={() => run(() => pay(r))}>Mark paid</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      <MonthlyBonus />
    </Page>
  );
}

type B = { referrer_id: string; username: string; public_id: number; role: string; verified: boolean; people: number; purchases_bdt: number; commission_bdt: number; bonus_bdt: number; paid: boolean; paid_at: string | null; note: string | null };

/** Monthly bonus: a share of everything each inviter's people bought in a finished month. Pay by hand, then mark it paid. */
function MonthlyBonus() {
  const run = useRun();
  const now = new Date();
  const last = new Date(now.getFullYear(), now.getMonth() - 1, 1);
  const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-01`;
  const [month, setMonth] = useState(iso(last));
  const months = Array.from({ length: 12 }, (_, i) => new Date(now.getFullYear(), now.getMonth() - i, 1));
  const data = useAsync(() => rpc<{ month: string; finished: boolean; pct: number; rows: B[] }>("admin_referral_bonuses", { p_month: month }), [month]);
  const rows = data.data?.rows ?? [];
  const pct = Math.round((data.data?.pct ?? 0.03) * 100);
  const pay = async (b: B) => {
    const note = prompt(`Mark the ${tk(b.bonus_bdt)} monthly bonus as paid to ${b.username}? Add a note (e.g. bKash TrxID):`, "");
    if (note === null) return;
    await rpc("admin_referral_bonus_pay", { p_referrer: b.referrer_id, p_month: month, p_note: note });
    data.reload();
  };
  return (
    <>
      <div className="row mb" style={{ marginTop: 24, justifyContent: "space-between" }}>
        <h3 style={{ margin: 0 }}>Monthly bonus ({pct}% of the month's purchases)</h3>
        <select value={month} onChange={(e) => setMonth(e.target.value)}>
          {months.map((d) => <option key={iso(d)} value={iso(d)}>{d.toLocaleString(undefined, { month: "long", year: "numeric" })}</option>)}
        </select>
      </div>
      {data.loading ? <Loading err={data.err} /> : !rows.length ? <Empty>No purchases by invited people in this month</Empty> : (
        <div className="card tw">
          <table>
            <thead><tr><th>Inviter</th><th>ID</th><th>Role</th><th>People</th><th>They bought</th><th>{pct}% bonus</th><th>Status</th><th /></tr></thead>
            <tbody>{rows.map((b) => (
              <tr key={b.referrer_id}>
                <td><b>{b.username}</b> {b.verified ? <span className="sm" style={{ color: "#6fd08c" }}>✓ ID</span> : null}</td><td>{b.public_id}</td><td className="sm">{b.role}</td><td>{b.people}</td>
                <td>{tk(b.purchases_bdt)}</td><td><b>{tk(b.bonus_bdt)}</b></td>
                <td className="sm">{b.paid ? `Paid ${when(b.paid_at ?? "")}${b.note ? " · " + b.note : ""}` : data.data?.finished ? "To pay" : "Month not over"}</td>
                <td className="act">{!b.paid && data.data?.finished && <button className="gold sm" onClick={() => run(() => pay(b), "Marked as paid")}>Mark paid</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </>
  );
}

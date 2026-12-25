"use client";
// Weekly pay of appointed staff: the app keeps the account, the team checks it here and pays outside the app.
import Link from "next/link";
import { useState } from "react";
import { fmt, rpc, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A, type ArtKey } from "@/lib/art";
import { face, LockTag, taka } from "@/components/kit";
import { Loading, Modal, useAsync } from "@/components/ui";

type Row = {
  user_id: string; username: string; public_id: number; role: string; verified: boolean;
  gift_coins: number; gifts: number; gift_bdt: number; flagged_bdt: number;
  buyer_coins: number; buyers: number; sales_bdt: number; referral_bdt: number; bonus_bdt: number;
  total_bdt: number; paid_bdt: number;
};
type Sheet = { week_start: string; week_end: string; finished: boolean; rows: Row[]; unpaid_weeks: string[] };
type Line = { at: string; from: string; coins: number; bdt: number; status: string; paid_bdt?: number };
type Detail = { gifts: Line[]; topups: Line[]; payments: { at: string; bdt: number; ref: string }[] };

const ROLE: Record<string, string> = { host: "Host", bd: "BD", moderator: "Moderator", user: "Referral" };
const day = (iso: string) => new Date(iso).toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "Asia/Dhaka" });
const inside = (iso: string, days: number) => new Date(new Date(iso).getTime() + days * 864e5 + 3600e3).toISOString();

export default function Finance() {
  const me = useMe()!;
  const [week, setWeek] = useState(() => new Date(Date.now() - 7 * 864e5).toISOString());
  const [open, setOpen] = useState<Row | null>(null);
  const q = useAsync(() => rpc<Sheet>("admin_staff_pay_sheet", { p_week: week }), [week]);
  const revenue = useAsync(() => rpc<{ days: { bdt: number }[] | null }>("admin_overview"), []);
  const canPay = roleKey(me) !== "superintendent";
  if (q.loading || q.err || !q.data) return <Loading err={q.err} />;
  const s = q.data;
  const sum = (f: (r: Row) => number) => s.rows.reduce((a, r) => a + Number(f(r)), 0);
  const kpis: [string, string, ArtKey][] = [
    ["THIS WEEK REVENUE", taka((revenue.data?.days ?? []).slice(-7).reduce((a, d) => a + Number(d.bdt), 0)), "cash"],
    ["HOST PAY", taka(sum((r) => r.gift_bdt)), "starmedal"],
    ["BD + MODERATOR + REFERRAL", taka(sum((r) => Number(r.referral_bdt) + Number(r.bonus_bdt))), "handshake"],
    ["TO PAY", taka(sum((r) => r.total_bdt)), "target"],
  ];

  return (
    <div>
      <div className="row mb" style={{ gap: 8, alignItems: "center", flexWrap: "wrap" }}>
        <button className="ghost sm" onClick={() => setWeek(inside(s.week_start, -7))}>‹ Week before</button>
        <b>{day(s.week_start)} – {day(inside(s.week_start, 6))}</b>
        <button className="ghost sm" disabled={!s.finished} onClick={() => setWeek(inside(s.week_start, 7))}>Next week ›</button>
        {!s.finished && <span className="muted sm">running week — pay after Friday</span>}
        {s.unpaid_weeks.map((w) => <button key={w} className="ghost sm" onClick={() => setWeek(inside(w, 0))}>Unpaid: {day(w)}</button>)}
      </div>
      <div className="kpis">{kpis.map(([l, v, art], i) => <div key={l} className="card kpi tilt" style={{ ["--i" as string]: i }}><img src={A[art]} alt="" /><small>{l}</small><b>{v}</b></div>)}</div>
      <div className="card" style={{ marginTop: 14 }}>
        <h3>Weekly payouts · paid by hand in taka <small>{s.rows.filter((r) => Number(r.total_bdt) > 0).length} waiting</small></h3>
        {!s.rows.length ? <div className="empty"><img src={A.cash} alt="" />No appointed staff yet</div> : (
          <div className="tw"><table className="tbl">
            <thead><tr><th>Person</th><th>Type</th><th>Coins</th><th>Based on</th><th>Amount</th><th>Status</th><th>Action</th></tr></thead>
            <tbody>{s.rows.map((r, i) => {
              const due = Number(r.total_bdt) > 0;
              return (
                <tr key={r.user_id} style={{ ["--i" as string]: i }}>
                  <td><div className="who"><img src={face({ id: r.user_id })} alt="" /><div><b>{r.username}</b><small>ID {r.public_id}{r.verified ? "" : " · no ID check"}</small></div></div></td>
                  <td>{ROLE[r.role] ?? r.role}</td>
                  <td>{fmt(Number(r.gift_coins) + Number(r.buyer_coins))}</td>
                  <td style={{ color: "var(--mute)" }}>
                    {Number(r.gift_bdt) > 0 && <div>30% of {r.gifts} gifts = {taka(r.gift_bdt)}</div>}
                    {Number(r.referral_bdt) > 0 && <div>10% of {taka(r.sales_bdt)} top-ups = {taka(r.referral_bdt)}</div>}
                    {Number(r.bonus_bdt) > 0 && <div>Level bonus {taka(r.bonus_bdt)}</div>}
                    {Number(r.flagged_bdt) > 0 && <div style={{ color: "#e85a4a" }}>{taka(r.flagged_bdt)} held for review</div>}
                  </td>
                  <td><b style={{ color: "#7ff0cf" }}>{taka(r.total_bdt)}</b></td>
                  <td>{due ? <span className="chip wait">Pending</span> : Number(r.paid_bdt) > 0 ? <span className="chip">Paid {taka(r.paid_bdt)}</span> : "—"}</td>
                  <td><button type="button" className={due && s.finished && canPay ? "btn gold" : "ghost sm"} onClick={() => setOpen(r)}>{due && s.finished && canPay ? "Check & pay" : "Details"}</button></td>
                </tr>
              );
            })}</tbody>
          </table></div>
        )}
        {!canPay && <LockTag>View only</LockTag>}
        <small className="muted">Coins can never be withdrawn. The app only keeps the account; the team pays outside the app. Monthly 3% bonus: <Link href="/referrals/">Referrals</Link>. <Link href="/host-salary/">Host salary</Link> stays off.</small>
      </div>
      {open && <Check row={open} week={s.week_start} canPay={canPay && s.finished} onClose={() => setOpen(null)} onPaid={() => { setOpen(null); q.reload(); }} />}
    </div>
  );
}

/** Every gift and top-up behind the amount, then mark it paid with the transaction ID. */
function Check({ row, week, canPay, onClose, onPaid }: { row: Row; week: string; canPay: boolean; onClose: () => void; onPaid: () => void }) {
  const run = useRun();
  const [ref, setRef] = useState("");
  const d = useAsync(() => rpc<Detail>("admin_staff_pay_detail", { p_user: row.user_id, p_week: inside(week, 0) }), [row.user_id]);
  const due = Number(row.total_bdt);
  const pay = () => run(async () => { await rpc("admin_staff_pay", { p_user: row.user_id, p_week: inside(week, 0), p_ref: ref, p_expect: row.total_bdt }); onPaid(); }, "Marked as paid");
  const table = (title: string, rows: Line[]) => !!rows.length && (
    <>
      <h4>{title}</h4>
      <div className="tw"><table className="tbl">
        <thead><tr><th>When</th><th>From</th><th>Coins</th><th>Taka</th><th>Status</th></tr></thead>
        <tbody>{rows.map((g, i) => <tr key={i}><td>{when(g.at)}</td><td>{g.from}</td><td>{fmt(g.coins ?? 0)}</td><td>{taka(g.bdt)}</td><td>{g.status}</td></tr>)}</tbody>
      </table></div>
    </>
  );
  return (
    <Modal title={`${row.username} · ${taka(due)}`} onClose={onClose} wide>
      {d.loading || !d.data ? <Loading err={d.err} /> : (
        <>
          {table("Gifts paid with bought coins (30%)", d.data.gifts)}
          {table("Top-ups by their users (10%)", d.data.topups)}
          {d.data.payments.map((p, i) => <p key={i} className="muted sm">Paid {taka(p.bdt)} · {p.ref} · {when(p.at)}</p>)}
          {!d.data.gifts.length && !d.data.topups.length && <p className="muted">Nothing in this week.</p>}
        </>
      )}
      {canPay && due > 0 && (
        <div className="row" style={{ gap: 8, marginTop: 12, flexWrap: "wrap" }}>
          <input value={ref} onChange={(e) => setRef(e.target.value)} placeholder="bKash / bank transaction ID" />
          <button type="button" className="btn gold" disabled={!ref.trim() || !row.verified} onClick={pay}>Mark {taka(due)} paid</button>
          {!row.verified && <span className="muted sm">ID check needed first</span>}
        </div>
      )}
    </Modal>
  );
}

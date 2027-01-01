"use client";
// Salary and commission of official roles. The app only keeps the account; the team checks it here
// and pays outside the app (bKash / bank), then marks each line paid with the transaction ID.
import { useState } from "react";
import { fmt, rpc } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { ROLE_LABEL } from "@/components/roles";
import { A, type ArtKey } from "@/lib/art";
import { face, LockTag, taka } from "@/components/kit";
import { Loading, Modal, useAsync } from "@/components/ui";

type Row = {
  user_id: string; username: string; public_id: number; role: string;
  sales?: number; base: number; rate: number; amount: number; cut?: number; bonus_rate?: number; count?: number; share_of?: number;
  paid: { amount: number; ref: string; at: string } | null;
};
type Plan = Record<string, number>;
type Sheet = {
  kind: "week" | "month"; period: string; end: string; finished: boolean; owner: boolean; plan: Plan;
  income: number; net?: number; cost?: number; fund?: number; bd_weeks?: number; rows: Row[];
};
type Member = { user_id: string; username: string; public_id: number; role: string; reports_to: string | null; cs: boolean };
type Tab = "month" | "week" | "team" | "rules";

const label = (r: string) => (r === "cs" ? "CS team" : ROLE_LABEL[r] ?? r);
const day = (iso: string) => new Date(iso + "T00:00:00").toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
const shift = (period: string, kind: string, n: number) => {
  const d = new Date(period + "T00:00:00Z");
  if (kind === "week") d.setUTCDate(d.getUTCDate() + 7 * n); else d.setUTCMonth(d.getUTCMonth() + n);
  return d.toISOString().slice(0, 10);
};
// last finished week / last month
const lastWeek = () => new Date(Date.now() - 7 * 864e5).toISOString().slice(0, 10);

function basis(r: Row, kind: string) {
  if (kind === "week") return `${taka(r.sales)} − ${taka(r.cut)} = ${taka(r.base)} × ${r.rate}%`;
  if (r.role === "bd") return r.rate ? `${taka(r.base)} × ${r.rate}% (month of ${taka(r.sales)})` : `Month sales ${taka(r.sales)} · target not reached`;
  if (r.role === "moderator") return `Team ${taka(r.sales)} · net ${taka(r.base)} × ${r.rate}% · ${r.count} active BD`;
  const share = (r.share_of ?? 1) > 1 ? ` ÷ ${r.share_of}` : "";
  if (r.role === "superintendent") return `Net ${taka(r.base)} × ${r.rate}%${share} · ${r.count} successful moderators`;
  return `Net ${taka(r.base)} × ${r.rate}%${share}`;
}

export default function Salary() {
  const [tab, setTab] = useState<Tab>("month");
  const tabs: [Tab, string][] = [["month", "Monthly salary"], ["week", "BD weekly"], ["team", "Team"], ["rules", "Rules"]];
  return (
    <div>
      <div className="row mb" style={{ gap: 8, flexWrap: "wrap" }}>
        {tabs.map(([k, l]) => <button key={k} type="button" className={tab === k ? "btn gold" : "ghost sm"} onClick={() => setTab(k)}>{l}</button>)}
      </div>
      {tab === "team" ? <Team /> : tab === "rules" ? <Rules /> : <Sheetview key={tab} kind={tab} />}
    </div>
  );
}

function Sheetview({ kind }: { kind: "week" | "month" }) {
  const [date, setDate] = useState(() => (kind === "week" ? lastWeek() : new Date().toISOString().slice(0, 10)));
  const [open, setOpen] = useState<Row | null>(null);
  const q = useAsync(() => rpc<Sheet>("admin_pay_sheet", { p_kind: kind, p_date: date }), [date]);
  if (q.loading || q.err || !q.data) return <Loading err={q.err} />;
  const s = q.data;
  const total = s.rows.reduce((a, r) => a + Number(r.amount), 0);
  const due = s.rows.reduce((a, r) => a + (r.paid ? 0 : Number(r.amount)), 0);
  const kpis: [string, string, ArtKey][] = kind === "month"
    ? [["MONEY IN", taka(s.income), "cash"], ["NET AFTER COSTS", taka(s.net), "coinstack"], ["SALARY TO PAY", taka(due), "target"], ["APP FUND", taka(s.fund), "shieldfam"]]
    : [["MONEY IN", taka(s.income), "cash"], ["BD COMMISSION", taka(total), "handshake"], ["TO PAY", taka(due), "target"]];

  const csv = () => {
    const lines = [["Name", "ID", "Role", "Sales", "Base", "Rate %", "Amount", "Paid ref"], ...s.rows.map((r) => [r.username, r.public_id, label(r.role), r.sales ?? "", r.base, r.rate, r.amount, r.paid?.ref ?? ""])]
      .map((l) => l.map((v) => `"${String(v).replace(/"/g, '""')}"`).join(",")).join("\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob(["\ufeff" + lines], { type: "text/csv" }));
    a.download = `adda-${kind}-salary-${s.period}.csv`;
    a.click();
  };

  return (
    <>
      <div className="row mb" style={{ gap: 8, alignItems: "center", flexWrap: "wrap" }}>
        <button type="button" className="ghost sm" onClick={() => setDate(shift(s.period, kind, -1))}>‹ Before</button>
        <b>{day(s.period)} – {day(s.end)}</b>
        <button type="button" className="ghost sm" disabled={!s.finished} onClick={() => setDate(shift(s.period, kind, 1))}>Next ›</button>
        {!s.finished && <span className="muted sm">still running: pay after it ends</span>}
        <span style={{ flex: 1 }} />
        <button type="button" className="ghost sm" disabled={!s.rows.length} onClick={csv}>Download CSV</button>
      </div>
      <div className="kpis">{kpis.map(([l, v, art], i) => <div key={l} className="card kpi tilt" style={{ ["--i" as string]: i }}><img src={A[art]} alt="" /><small>{l}</small><b>{v}</b></div>)}</div>
      <div className="card" style={{ marginTop: 14 }}>
        <h3>{kind === "week" ? "BD weekly commission" : "Monthly salary"} <small>{s.rows.filter((r) => !r.paid && Number(r.amount) > 0).length} waiting</small></h3>
        {!s.rows.length ? <div className="empty"><img src={A.cash} alt="" />No appointed staff yet. Give roles in Staff &amp; roles.</div> : (
          <div className="tw"><table className="tbl">
            <thead><tr><th>Person</th><th>Post</th><th>Calculation</th><th>Amount</th><th>Status</th><th>Action</th></tr></thead>
            <tbody>{s.rows.map((r, i) => {
              const owed = !r.paid && Number(r.amount) > 0;
              const mine = s.owner || !["admin", "superadmin"].includes(r.role);
              return (
                <tr key={r.user_id} style={{ ["--i" as string]: i }}>
                  <td><div className="who"><img src={face({ id: r.user_id })} alt="" /><div><b>{r.username}</b><small>ID {r.public_id}</small></div></div></td>
                  <td>{label(r.role)}</td>
                  <td style={{ color: "var(--mute)" }}>{basis(r, kind)}</td>
                  <td><b style={{ color: "#7ff0cf" }}>{taka(r.paid ? r.paid.amount : r.amount)}</b></td>
                  <td>{r.paid ? <span className="chip">Paid · {r.paid.ref}</span> : owed ? <span className="chip wait">Pending</span> : "—"}</td>
                  <td>{owed && s.finished && mine ? <button type="button" className="btn gold" onClick={() => setOpen(r)}>Pay</button> : owed && !mine ? <LockTag>Super Admin</LockTag> : null}</td>
                </tr>
              );
            })}</tbody>
          </table></div>
        )}
        <small className="muted">The app only keeps the account; the team pays outside the app. Money in = agent stock, gateway payments and orders paid to the company&apos;s own numbers.{kind === "month" ? " The BD line here is the monthly bonus; weekly commission is on the BD weekly tab." : ""}</small>
      </div>
      {open && <Pay row={open} sheet={s} onClose={() => setOpen(null)} onPaid={() => { setOpen(null); q.reload(); }} />}
    </>
  );
}

function Pay({ row, sheet, onClose, onPaid }: { row: Row; sheet: Sheet; onClose: () => void; onPaid: () => void }) {
  const run = useRun();
  const [ref, setRef] = useState("");
  const pay = () => run(async () => { await rpc("admin_pay_mark", { p_user: row.user_id, p_kind: sheet.kind, p_date: sheet.period, p_ref: ref, p_expect: row.amount }); onPaid(); }, "Marked as paid");
  return (
    <Modal title={`${row.username} · ${taka(row.amount)}`} onClose={onClose}>
      <p className="muted">{basis(row, sheet.kind)}</p>
      <div className="row" style={{ gap: 8, flexWrap: "wrap" }}>
        <input value={ref} onChange={(e) => setRef(e.target.value)} placeholder="bKash / bank transaction ID" />
        <button type="button" className="btn gold" disabled={!ref.trim()} onClick={pay}>Mark paid</button>
      </div>
    </Modal>
  );
}

function Team() {
  const run = useRun();
  const [csId, setCsId] = useState("");
  const q = useAsync(() => rpc<Member[]>("admin_pay_team"), []);
  if (q.loading || q.err || !q.data) return <Loading err={q.err} />;
  const all = q.data;
  const leads = (role: string) => all.filter((m) => m.role === (role === "bd" ? "moderator" : "superintendent"));
  const setLead = (m: Member, lead: string) => run(async () => { await rpc("admin_pay_set_lead", { p_user: m.user_id, p_lead: lead || null }); q.reload(); }, "Saved");
  const setCs = (id: number, on: boolean) => run(async () => { await rpc("admin_pay_set_cs", { p_public_id: id, p_on: on }); setCsId(""); q.reload(); }, "Saved");
  return (
    <div className="card">
      <h3>Who works under whom</h3>
      {!all.length ? <div className="empty"><img src={A.group} alt="" />Give BD, Moderator and Superintendent roles in Staff &amp; roles first.</div> : (
        <div className="tw"><table className="tbl">
          <thead><tr><th>Person</th><th>Post</th><th>Works under</th></tr></thead>
          <tbody>{all.map((m) => (
            <tr key={m.user_id}>
              <td><div className="who"><img src={face({ id: m.user_id })} alt="" /><div><b>{m.username}</b><small>ID {fmt(m.public_id).replace(/,/g, "")}</small></div></div></td>
              <td>{m.cs ? "CS team" : label(m.role)}</td>
              <td>
                {m.cs ? <button type="button" className="ghost sm" onClick={() => setCs(m.public_id, false)}>Remove from CS</button>
                  : m.role === "superintendent" ? <span className="muted">Admin</span>
                  : <select value={m.reports_to ?? ""} onChange={(e) => setLead(m, e.target.value)}>
                      <option value="">Not set</option>
                      {leads(m.role).map((l) => <option key={l.user_id} value={l.user_id}>{l.username}</option>)}
                    </select>}
              </td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      <div className="row" style={{ gap: 8, marginTop: 12, flexWrap: "wrap" }}>
        <input value={csId} onChange={(e) => setCsId(e.target.value.replace(/\D/g, ""))} inputMode="numeric" placeholder="Adda ID of a CS member" />
        <button type="button" className="ghost sm" disabled={!csId} onClick={() => setCs(Number(csId), true)}>Add to CS team</button>
      </div>
    </div>
  );
}

const FIELDS: [string, string][] = [
  ["fee_pct", "Payment fee (cost)"], ["server_pct", "Server and voice (cost)"], ["sa_pct", "Super Admin, of net"], ["admin_pct", "Admin, of net"],
  ["fund_pct", "App fund, of net"], ["si_pct", "Superintendent, of net"], ["mod_pct", "Moderator, of team net"], ["cs_pct", "CS team, of net"],
  ["bd_cut_pct", "Kept from BD sales for charges"], ["bd_month_pct", "BD monthly bonus"],
];

function Rules() {
  const run = useRun();
  const q = useAsync(() => rpc<Sheet>("admin_pay_sheet", { p_kind: "month" }), []);
  const [edit, setEdit] = useState<Record<string, string>>({});
  if (q.loading || q.err || !q.data) return <Loading err={q.err} />;
  const { plan, owner } = q.data;
  const changes = Object.fromEntries(Object.entries(edit).filter(([k, v]) => v !== "" && Number(v) !== plan[k]).map(([k, v]) => [k, Number(v)]));
  const save = () => run(async () => { await rpc("admin_pay_set_plan", { p_changes: changes }); setEdit({}); q.reload(); }, "Saved");
  return (
    <div className="card">
      <h3>Percentages</h3>
      <div className="tw"><table className="tbl"><tbody>{FIELDS.map(([k, l]) => (
        <tr key={k}><td>{l}</td><td style={{ width: 160 }}>
          {owner ? <input inputMode="decimal" value={edit[k] ?? String(plan[k])} onChange={(e) => setEdit({ ...edit, [k]: e.target.value.replace(/[^\d.]/g, "") })} style={{ width: 90 }} /> : <b>{plan[k]}</b>} %
        </td></tr>
      ))}</tbody></table></div>
      {owner ? <button type="button" className="btn gold" style={{ marginTop: 12 }} disabled={!Object.keys(changes).length} onClick={save}>Save</button> : <LockTag>Only the Super Admin can change these</LockTag>}
      <h4>Targets</h4>
      <p className="muted sm">BD week: under ৳10,000 → 5%, ৳10,000+ → 8%, ৳50,000+ → 10%. Month ৳2,00,000+ → 3% more.</p>
      <p className="muted sm">Moderator bonus (team sales and active BD, both): ৳3 lakh/3 → 2%, ৳7 lakh/5 → 2.5%, ৳15 lakh/10 → 3%. Active BD: ৳10,000+ in the month.</p>
      <p className="muted sm">Superintendent bonus (sales and successful moderators, both): ৳10 lakh/2 → 2%, ৳20 lakh/3 → 2.5%, ৳40 lakh/5 → 3%.</p>
    </div>
  );
}

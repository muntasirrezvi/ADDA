"use client";
import { useState } from "react";
import { rpc } from "@/lib/supabase";
import { useRun, useToast } from "@/components/Shell";
import { Empty, Loading, Page, useAsync } from "@/components/ui";

type Row = {
  id: number; user_id: string; username: string; public_id: number; role: string; verified: boolean; phone: string | null;
  payers: number; new_refs: number; sales: number; commission: number; level: number; bonus: number; total: number;
  status: "pending" | "paid"; paid_at: string | null; note: string | null;
};
type Sheet = { week_start: string; week_end: string; finished: boolean; rows: Row[]; weeks: { week_start: string; total: number; unpaid: number | null }[] };

const tk = (n: number) => "৳" + Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 });
const day = (iso: string) => new Date(iso).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "Asia/Dhaka" });
const prevWeek = () => new Date(Date.now() - 7 * 864e5).toISOString();

export default function Salary() {
  const run = useRun();
  const toast = useToast();
  const [week, setWeek] = useState<string>(prevWeek());
  const sheet = useAsync(() => rpc<Sheet>("admin_salary_sheet", { p_week: week }), [week]);
  const s = sheet.data;
  const rows = s?.rows ?? [];
  const sum = (f: (r: Row) => number) => rows.reduce((a, r) => a + Number(f(r)), 0);
  const shift = (d: number) => s && setWeek(new Date(new Date(s.week_start).getTime() + d * 7 * 864e5 + 3600e3).toISOString());

  const pay = async (r: Row) => {
    const note = prompt(`Mark ${tk(r.total)} as paid to ${r.username}? Add a note (e.g. bKash TrxID):`, "");
    if (note === null) return;
    const res = await rpc<{ pending_approval?: boolean }>("admin_salary_pay", { p_id: r.id, p_note: note });
    toast(res?.pending_approval ? "Sent to the owner for approval" : "Marked as paid");
    sheet.reload();
  };

  const csv = () => {
    if (!s) return;
    const head = ["Name", "ID", "Role", "Phone", "Paying friends", "New friends", "Friends' purchases", "Commission", "Level", "Bonus", "Salary", "Status", "Paid at", "Note"];
    const lines = rows.map((r) => [r.username, r.public_id, r.role, r.phone ?? "", r.payers, r.new_refs, r.sales, r.commission, r.level, r.bonus, r.total, r.status, r.paid_at ?? "", r.note ?? ""]
      .map((v) => `"${String(v).replace(/"/g, '""')}"`).join(","));
    const blob = new Blob([[head.join(","), ...lines].join("\n")], { type: "text/csv" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `adda-salary-${s.week_start.slice(0, 10)}.csv`;
    a.click();
  };

  return (
    <Page title="Weekly salary" sub="Referral salary for each week (Saturday to Friday, Bangladesh time): 10% commission on everything their friends bought + a level bonus when the week's targets are hit. Pay by hand, then mark each line paid — the commissions inside are marked paid too, so nothing is paid twice.">
      <div className="row mb" style={{ gap: 8, alignItems: "center", flexWrap: "wrap" }}>
        <button onClick={() => shift(-1)}>‹ Previous week</button>
        <b>{s ? `${day(s.week_start)} – ${day(new Date(new Date(s.week_end).getTime() - 1).toISOString())}` : "…"}</b>
        <button onClick={() => shift(1)} disabled={!s || !s.finished}>Next week ›</button>
        {s && !s.finished && <span className="muted sm">(running week — numbers still change, pay after Friday)</span>}
        <span style={{ flex: 1 }} />
        <button onClick={csv} disabled={!rows.length}>Download CSV</button>
      </div>
      <div className="grid g2 mb">
        <div className="card"><span className="muted sm">Salary this week</span><h2>{tk(sum((r) => r.total))}</h2></div>
        <div className="card"><span className="muted sm">Still to pay</span><h2>{tk(sum((r) => (r.status === "pending" ? r.total : 0)))}</h2></div>
        <div className="card"><span className="muted sm">Friends' purchases</span><h2>{tk(sum((r) => r.sales))}</h2></div>
        <div className="card"><span className="muted sm">Bonuses</span><h2>{tk(sum((r) => r.bonus))}</h2></div>
      </div>
      {sheet.loading ? <Loading err={sheet.err} /> : !rows.length ? <Empty>No referral purchases in this week</Empty> : (
        <div className="card tw mb">
          <table>
            <thead><tr><th>Name</th><th>ID</th><th>Phone</th><th>Paying friends</th><th>New friends</th><th>Friends bought</th><th>Commission</th><th>Level</th><th>Bonus</th><th>Salary</th><th>Status</th><th /></tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={r.id}>
                <td><b>{r.username}</b> <span className="muted sm">{r.role !== "user" ? r.role : ""}</span> {r.verified ? <span className="sm" style={{ color: "#6fd08c" }}>✓ ID</span> : <span className="sm" style={{ color: "#e85a4a" }}>no ID</span>}</td>
                <td>{r.public_id}</td><td className="sm">{r.phone ?? "—"}</td><td>{r.payers}</td><td>{r.new_refs}</td><td>{tk(r.sales)}</td>
                <td>{tk(r.commission)}</td><td>{r.level ? `Lv.${r.level}` : "—"}</td><td>{tk(r.bonus)}</td>
                <td style={{ color: "#f2c46b" }}><b>{tk(r.total)}</b></td>
                <td className="sm">{r.status === "paid" ? `Paid ${r.paid_at ? day(r.paid_at) : ""}${r.note ? " · " + r.note : ""}` : "To pay"}</td>
                <td className="act">{r.status === "pending" && s?.finished && r.verified && <button className="gold sm" onClick={() => run(() => pay(r))}>Mark paid</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      {!!s?.weeks.length && (
        <div className="card tw">
          <h3>Past sheets</h3>
          <table>
            <thead><tr><th>Week</th><th>Salary</th><th>Unpaid</th><th /></tr></thead>
            <tbody>{s.weeks.map((w) => (
              <tr key={w.week_start}>
                <td>{day(w.week_start)}</td><td>{tk(w.total)}</td><td>{tk(w.unpaid ?? 0)}</td>
                <td className="act"><button className="sm" onClick={() => setWeek(new Date(new Date(w.week_start).getTime() + 3600e3).toISOString())}>Open</button></td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

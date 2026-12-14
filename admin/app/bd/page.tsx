"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { isFinance, useMe } from "@/components/Shell";
import { Empty, Loading, Page, useAsync } from "@/components/ui";

type Row = { id: string; username: string; public_id: number; people: number; new_people: number; hosts: number; agents: number; recharge_coins: number; payers: number };
type Person = { id: string; username: string; public_id: number; role: string; joined: string; recharge_coins: number };
const n = (v: number) => Number(v).toLocaleString();

/** BD team: who each BD brought in (people who joined with the BD's Adda ID as referral code) and what they recharged. */
export default function BdTeam() {
  const me = useMe();
  const [days, setDays] = useState(30);
  const [open, setOpen] = useState<string | null>(null);
  const report = useAsync(() => rpc<Row[]>("bd_report", { p_days: days }), [days]);
  const rows = report.data ?? [];
  const pick = open ?? (me?.role === "bd" ? me.id : null);
  const people = useAsync(async () => (pick ? rpc<Person[]>("bd_people", { p_bd: pick, p_days: days }) : []), [pick, days]);
  const myCode = rows.find((r) => r.id === me?.id)?.public_id;
  return (
    <Page
      title="BD team"
      sub="New people join with a BD's Adda ID as their referral code (in their first 7 days, before their first purchase). Each BD sees only their own people; the manager and admins see every BD."
      actions={<select value={days} onChange={(e) => setDays(Number(e.target.value))}>{[7, 30, 90, 365].map((d) => <option key={d} value={d}>Last {d} days</option>)}</select>}
    >
      {me?.role === "bd" && myCode && (
        <div className="card mb"><span className="muted sm">Your referral code (give it to new hosts, agents and users)</span><h2 style={{ margin: "4px 0 0" }}>{myCode}</h2></div>
      )}
      {report.loading ? <Loading err={report.err} /> : !rows.length ? <Empty>No BDs yet. A manager or admin can give the BD role on the Staff page.</Empty> : (
        <div className="card tw mb">
          <table>
            <thead><tr><th>BD</th><th>ID / code</th><th>People</th><th>New ({days}d)</th><th>Hosts</th><th>Agents</th><th>Recharged ({days}d)</th><th>Payers</th><th /></tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={r.id} style={pick === r.id ? { background: "rgba(242,196,107,.08)" } : undefined}>
                <td><b>{r.username}</b></td><td>{r.public_id}</td><td>{n(r.people)}</td><td>{n(r.new_people)}</td><td>{n(r.hosts)}</td><td>{n(r.agents)}</td>
                <td><b>{n(r.recharge_coins)}</b> <span className="muted sm">coins</span></td><td>{n(r.payers)}</td>
                <td className="act">{(isFinance(me?.role) || r.id === me?.id) && <button className="sm ghost" onClick={() => setOpen(r.id)}>People</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      {pick && (
        <>
          <h3 className="mb">People brought by {rows.find((r) => r.id === pick)?.username ?? "this BD"}</h3>
          {people.loading ? <Loading err={people.err} /> : !people.data?.length ? <Empty>Nobody yet</Empty> : (
            <div className="card tw">
              <table>
                <thead><tr><th>Name</th><th>ID</th><th>Role</th><th>Joined</th><th>Recharged ({days}d)</th></tr></thead>
                <tbody>{people.data.map((p) => (
                  <tr key={p.id}><td><b>{p.username}</b></td><td>{p.public_id}</td><td>{p.role}</td><td className="sm">{when(p.joined)}</td><td>{n(p.recharge_coins)}</td></tr>
                ))}</tbody>
              </table>
            </div>
          )}
        </>
      )}
    </Page>
  );
}

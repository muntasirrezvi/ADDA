"use client";
import { useState } from "react";
import { fmt, rpc } from "@/lib/supabase";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type Day = { day: string; coins_bought: number | null; coins_free: number | null; coins_gifted: number | null; coins_bet: number | null; coins_won: number | null;
  diamonds_earned: number | null; diamonds_tasks: number | null; diamonds_spent: number | null };
type Agent = { agent_id: string; username: string; public_id: number; sales: number; coins: number; taka: number | null; expected: number; stock: number | null; low_price: boolean | null };
type Check = {
  since: string; days: Day[]; agents: Agent[];
  taka: { topups_bdt: number; referral_owed: number; referral_paid: number; salary_paid: number; waiting_owner: number };
  shared_phones: { device: string; model: string | null; accounts: number; users: { username: string; public_id: number }[] }[];
};
type Flag = { winner: string; winner_name: string; loser: string; loser_name: string; games: number; won: number; coins: number };
const n = (v: number | null | undefined) => fmt(v);
const tk = (v: number | null | undefined) => "৳" + Number(v ?? 0).toLocaleString(undefined, { maximumFractionDigits: 2 });

export default function Money() {
  const [days, setDays] = useState(7);
  const q = useAsync(() => rpc<Check>("admin_money_check", { p_days: days }), [days]);
  const c = q.data;
  const flags = useAsync(() => rpc<Flag[]>("admin_carrom_flags", { p_days: Math.max(days, 7) }), [days]);
  return (
    <Page title="Money check" sub="A daily look at where coins, diamonds and taka went — so a leak is seen early."
      actions={<select value={days} onChange={(e) => setDays(Number(e.target.value))}><option value={1}>Today</option><option value={7}>7 days</option><option value={30}>30 days</option></select>}>
      {q.loading || !c ? <Loading err={q.err} /> : (<>
        <div className="grid g2 mb">
          <div className="card"><span className="muted sm">Taka in (approved top-ups)</span><h2>{tk(c.taka.topups_bdt)}</h2></div>
          <div className="card"><span className="muted sm">Referral owed now</span><h2>{tk(c.taka.referral_owed)}</h2></div>
          <div className="card"><span className="muted sm">Referral + salary paid</span><h2>{tk(Number(c.taka.referral_paid) + Number(c.taka.salary_paid))}</h2></div>
          <div className="card"><span className="muted sm">Payments waiting for owner</span><h2>{c.taka.waiting_owner}</h2></div>
        </div>
        <h3>Day by day</h3>
        {!c.days.length ? <Empty>No activity</Empty> : (
          <div className="card tw mb"><table>
            <thead><tr><th>Day</th><th>Coins bought</th><th>Free coins</th><th>Gifted</th><th>Bet</th><th>Won</th><th>Diamonds earned</th><th>· from tasks</th><th>Diamonds spent</th></tr></thead>
            <tbody>{c.days.map((d) => (
              <tr key={d.day}><td>{d.day}</td><td>{n(d.coins_bought)}</td><td>{n(d.coins_free)}</td><td>{n(d.coins_gifted)}</td><td>{n(d.coins_bet)}</td>
                <td style={{ color: Number(d.coins_won) > Number(d.coins_bet) ? "#e85a4a" : undefined }}>{n(d.coins_won)}</td>
                <td>{n(d.diamonds_earned)}</td><td>{n(d.diamonds_tasks)}</td><td>{n(d.diamonds_spent)}</td></tr>
            ))}</tbody>
          </table></div>
        )}
        <h3>Coin agents</h3>
        {!c.agents.length ? <Empty>No agent sales</Empty> : (
          <div className="card tw mb"><table>
            <thead><tr><th>Agent</th><th>Sales</th><th>Coins sold</th><th>Taka taken</th><th>Expected</th><th>Stock left</th><th /></tr></thead>
            <tbody>{c.agents.map((a) => (
              <tr key={a.agent_id}><td><b>{a.username}</b> <span className="muted sm">{a.public_id}</span></td><td>{a.sales}</td><td>{n(a.coins)}</td>
                <td>{tk(a.taka)}</td><td>{tk(a.expected)}</td><td>{n(a.stock)}</td><td>{a.low_price ? <Badge tone="red">selling cheap</Badge> : null}</td></tr>
            ))}</tbody>
          </table></div>
        )}
        <h3>Carrom for coins: same pair, one side keeps winning</h3>
        <p className="muted sm">Two players with 5+ coin games against each other where one wins 80% or more — can be coins passed between accounts.</p>
        {flags.loading ? <Loading err={flags.err} /> : !flags.data?.length ? <Empty>None — good</Empty> : (
          <div className="card tw mb"><table>
            <thead><tr><th>Keeps winning</th><th>Keeps losing</th><th>Games</th><th>Won</th><th>Stakes</th></tr></thead>
            <tbody>{flags.data.map((f) => (
              <tr key={f.winner + f.loser}><td><b>{f.winner_name}</b></td><td>{f.loser_name}</td><td>{f.games}</td><td><Badge tone="red">{f.won}</Badge></td><td>{n(f.coins)}</td></tr>
            ))}</tbody>
          </table></div>
        )}
        <h3>Phones with more than 2 accounts</h3>
        <p className="muted sm">Only the first 2 accounts on a phone get the welcome bonus, check-in, diamond tasks, room boxes and lucky bags.</p>
        {!c.shared_phones.length ? <Empty>None — good</Empty> : (
          <div className="card tw"><table>
            <thead><tr><th>Phone</th><th>Model</th><th>Accounts</th><th>Who</th></tr></thead>
            <tbody>{c.shared_phones.map((p) => (
              <tr key={p.device}><td className="sm">{p.device}</td><td className="sm">{p.model ?? "—"}</td><td><b>{p.accounts}</b></td>
                <td className="sm">{p.users.map((u) => `${u.username} (${u.public_id})`).join(", ")}</td></tr>
            ))}</tbody>
          </table></div>
        )}
      </>)}
    </Page>
  );
}

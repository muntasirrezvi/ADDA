"use client";
import { useState } from "react";
import { fmt, rpc } from "@/lib/supabase";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type Row = { game?: string; day?: string; plays: number; players: number; bet: number; paid: number; kept: number; rtp: number | null; win_pct?: number | null };
type Top = { user_id: string; username: string; public_id: number; plays: number; bet: number; net: number };
type Income = { since: string; rate: number; rtp_setting: number; games: Row[]; days: Row[]; top: Top[] };

const n = (v: number | null | undefined) => fmt(v);
const tk = (v: number, rate: number) => "৳" + (Number(v) * rate).toLocaleString(undefined, { maximumFractionDigits: 0 });
const NAMES: Record<string, string> = {
  slots777: "Lucky 77", superace: "Super Ace", supergems: "Super Gems", sicbo: "Sic Bo", greedy: "Greedy", fruit: "Fruit Party",
  fruit777: "Old 77 Wheel", carwheel: "Car Wheel", luxcar: "Luxury Car", car8: "Luxury Car", crash: "Crash", mines: "Mines", fishing: "Fishing", bigsix: "Big Six", dice: "Dice", gems: "Gems", slots: "Slots", wheel: "Wheel",
};

export default function GameIncome() {
  const [days, setDays] = useState(7);
  const q = useAsync(() => rpc<Income>("admin_game_income", { p_days: days }), [days]);
  const c = q.data;
  const sum = (k: "bet" | "paid" | "kept" | "plays") => (c?.games ?? []).reduce((a, g) => a + Number(g[k] ?? 0), 0);
  const bet = sum("bet"), paid = sum("paid"), kept = sum("kept");
  const rtp = bet > 0 ? (100 * paid) / bet : 0;
  return (
    <Page title="Game income" sub="How many coins users bet in games, how many they got back, and how many stayed with the app."
      actions={<select value={days} onChange={(e) => setDays(Number(e.target.value))}><option value={1}>Today</option><option value={7}>7 days</option><option value={30}>30 days</option><option value={90}>90 days</option></select>}>
      {q.loading || !c ? <Loading err={q.err} /> : (<>
        <div className="grid g2 mb">
          <div className="card"><span className="muted sm">Coins bet</span><h2>{n(bet)}</h2><span className="muted sm">{n(sum("plays"))} plays</span></div>
          <div className="card"><span className="muted sm">Paid back to users</span><h2>{n(paid)}</h2><span className="muted sm">RTP {rtp.toFixed(1)}% (setting {(c.rtp_setting * 100).toFixed(0)}%)</span></div>
          <div className="card"><span className="muted sm">Kept by the app</span><h2 style={{ color: kept < 0 ? "#e85a4a" : undefined }}>{n(kept)}</h2><span className="muted sm">about {tk(kept, c.rate)}</span></div>
          <div className="card"><span className="muted sm">Note</span><p className="sm">Kept coins only turn into taka when users buy coins again. Coins from free bonuses are counted here too.</p></div>
        </div>
        <h3>By game</h3>
        {!c.games.length ? <Empty>No games played</Empty> : (
          <div className="card tw mb"><table>
            <thead><tr><th>Game</th><th>Plays</th><th>Players</th><th>Bet</th><th>Paid back</th><th>Kept</th><th>≈ Taka</th><th>RTP</th><th>Won more than bet</th></tr></thead>
            <tbody>{c.games.map((g) => (
              <tr key={g.game}><td><b>{NAMES[g.game ?? ""] ?? g.game}</b></td><td>{n(g.plays)}</td><td>{g.players}</td><td>{n(g.bet)}</td><td>{n(g.paid)}</td>
                <td style={{ color: g.kept < 0 ? "#e85a4a" : undefined }}>{n(g.kept)}</td><td>{tk(g.kept, c.rate)}</td>
                <td>{g.rtp == null ? "–" : Number(g.rtp) > 100 ? <Badge tone="red">{g.rtp}%</Badge> : `${g.rtp}%`}</td><td>{g.win_pct ?? "–"}%</td></tr>
            ))}</tbody>
          </table></div>
        )}
        <h3>Day by day</h3>
        {!c.days.length ? <Empty>No games played</Empty> : (
          <div className="card tw mb"><table>
            <thead><tr><th>Day</th><th>Plays</th><th>Players</th><th>Bet</th><th>Paid back</th><th>Kept</th><th>≈ Taka</th><th>RTP</th></tr></thead>
            <tbody>{c.days.map((d) => (
              <tr key={d.day}><td>{d.day}</td><td>{n(d.plays)}</td><td>{d.players}</td><td>{n(d.bet)}</td><td>{n(d.paid)}</td>
                <td style={{ color: d.kept < 0 ? "#e85a4a" : undefined }}>{n(d.kept)}</td><td>{tk(d.kept, c.rate)}</td><td>{d.rtp ?? "–"}%</td></tr>
            ))}</tbody>
          </table></div>
        )}
        <h3>Biggest winners</h3>
        <p className="muted sm">Users who took the most coins out of games in this period. Watch for the same names every week.</p>
        {!c.top.length ? <Empty>No players</Empty> : (
          <div className="card tw"><table>
            <thead><tr><th>User</th><th>Plays</th><th>Bet</th><th>Net</th></tr></thead>
            <tbody>{c.top.map((t) => (
              <tr key={t.user_id}><td><b>{t.username}</b> <span className="muted sm">{t.public_id}</span></td><td>{n(t.plays)}</td><td>{n(t.bet)}</td>
                <td style={{ color: t.net > 0 ? "#e85a4a" : "#3aa57a" }}>{t.net > 0 ? "+" : ""}{n(t.net)}</td></tr>
            ))}</tbody>
          </table></div>
        )}
      </>)}
    </Page>
  );
}

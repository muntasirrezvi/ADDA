"use client";
import { useState } from "react";
import { fmt, rpc } from "@/lib/supabase";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type Row = {
  user_id: string; username: string; public_id: number; gifts: number; gifters: number; valid_days: number;
  mic_minutes: number; level: number; coins: number; paid: boolean;
};
type Sheet = { week_start: string; week_end: string; finished: boolean; rows: Row[]; total_coins: number };

const day = (iso: string) => new Date(iso).toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "Asia/Dhaka" });
const prevWeek = () => new Date(Date.now() - 7 * 864e5).toISOString();

export default function HostSalary() {
  const [week, setWeek] = useState<string>(prevWeek());
  const q = useAsync(() => rpc<Sheet>("admin_host_salaries", { p_week: week }), [week]);
  const s = q.data;
  const shift = (d: number) => s && setWeek(new Date(new Date(s.week_start).getTime() + d * 7 * 864e5 + 3600e3).toISOString());
  return (
    <Page title="Host salary" sub="Weekly coin salary for hosts: gifts received + valid days (60+ minutes on the mic). Hosts collect it themselves in the app after the week ends. Levels are in Settings → host_salary_levels."
      actions={<div className="row"><button className="ghost sm" onClick={() => shift(-1)}>← Week before</button><button className="ghost sm" onClick={() => shift(1)}>Next week →</button></div>}>
      {q.loading || !s ? <Loading err={q.err} /> : (<>
        <div className="grid g2 mb">
          <div className="card"><span className="muted sm">Week</span><h2>{day(s.week_start)} – {day(new Date(new Date(s.week_end).getTime() - 864e5).toISOString())}</h2>{!s.finished && <Badge tone="gold">running</Badge>}</div>
          <div className="card"><span className="muted sm">Salary earned (coins)</span><h2>{fmt(s.total_coins)}</h2></div>
        </div>
        {!s.rows.length ? <Empty>No host activity this week</Empty> : (
          <div className="card tw"><table>
            <thead><tr><th>Host</th><th>Gifts received</th><th>Gifters</th><th>Valid days</th><th>Mic time</th><th>Level</th><th>Salary</th><th /></tr></thead>
            <tbody>{s.rows.map((r) => (
              <tr key={r.user_id}>
                <td><b>{r.username}</b> <span className="muted sm">{r.public_id}</span></td>
                <td>{fmt(r.gifts)}</td><td>{r.gifters}</td><td>{r.valid_days}/7</td>
                <td>{Math.floor(r.mic_minutes / 60)}h {r.mic_minutes % 60}m</td>
                <td>{r.level ? <Badge tone="gold">Lv {r.level}</Badge> : "—"}</td>
                <td>{r.coins ? fmt(r.coins) : "—"}</td>
                <td>{r.paid ? <Badge tone="green">collected</Badge> : r.coins > 0 && s.finished ? <Badge tone="dim">not collected</Badge> : null}</td>
              </tr>
            ))}</tbody>
          </table></div>
        )}
      </>)}
    </Page>
  );
}

"use client";
// Overview, laid out like the approved console. Every figure comes from the database.
import { useRouter } from "next/navigation";
import { rpc } from "@/lib/supabase";
import { useMe } from "@/components/Shell";
import { canOpen, roleKey } from "@/components/roles";
import { A, type ArtKey } from "@/lib/art";
import { face, LockTag, short, taka } from "@/components/kit";
import { Empty, Loading, Modal, useAsync } from "@/components/ui";
import Link from "next/link";
import { useState } from "react";
import { fmt, when } from "@/lib/supabase";
import VoiceMinutes from "@/components/VoiceMinutes";

type O = {
  days: { day: string; bdt: number }[] | null; topup_coins: number; topup_coins_yesterday: number; online: number; live_rooms: number;
  new_users: number; new_users_yesterday: number; open_reports: number; appeals: number; topups_waiting: number; payouts_waiting: number;
  agents: { name: string; coins: number }[]; hours: number[];
  feed: { username: string; avatar_url: string | null; avatar_preset: number | null; what: string; v: string; at: string }[];
};

/** The planned split of every ৳100 (the pricing plan, not a measured figure). */
const SPLIT: [string, number, string][] = [["Hosts (gift %)", 30, "#b27cff"], ["Referral + bonus", 9, "#3fc4ff"], ["BD 10%", 6, "#22c39a"], ["Agent discount", 8, "#1a8fd6"], ["Servers & fees", 6, "#ff8aa5"], ["Your profit", 41, "#ffd98a"]];

const vs = (now: number, before: number) => (before ? `${now >= before ? "+" : ""}${Math.round(((now - before) / before) * 1000) / 10}% vs yesterday` : now ? "Nothing yesterday" : "Nothing yet today");
const ago = (iso: string) => {
  const m = Math.max(0, Math.round((Date.now() - new Date(iso).getTime()) / 60000));
  return m < 1 ? "just now" : m < 60 ? `${m}m ago` : m < 1440 ? `${Math.round(m / 60)}h ago` : `${Math.round(m / 1440)}d ago`;
};

function Spark({ a, c }: { a: number[]; c: string }) {
  if (a.length < 2) return null;
  const mx = Math.max(...a), mn = Math.min(...a);
  const pts = a.map((v, i) => `${((i / (a.length - 1)) * 100).toFixed(1)},${(30 - ((v - mn) / (mx - mn || 1)) * 26).toFixed(1)}`).join(" ");
  return <svg className="spark" viewBox="0 0 100 32" preserveAspectRatio="none"><polyline points={pts} fill="none" stroke={c} strokeWidth="2.2" strokeLinecap="round" vectorEffect="non-scaling-stroke" style={{ filter: `drop-shadow(0 0 4px ${c})` }} /></svg>;
}

type Card = "revenue" | "topups" | "online" | "new_users" | "margin" | "reports";
/** title and the full page behind each card */
const PAGES: Record<Card, [string, string]> = {
  revenue: ["Revenue today", "/money/"], topups: ["Top-ups today", "/topups/"], online: ["Online now", "/rooms/"],
  new_users: ["New users today", "/users/"], margin: ["Profit margin (plan)", "/finance/"], reports: ["Open reports", "/reports/"],
};

function Details({ card, go, onClose }: { card: Card; go: boolean; onClose: () => void }) {
  const [title, page] = PAGES[card];
  const { data, loading, err } = useAsync(async () => card === "margin"
    ? SPLIT.map(([part, share]) => ({ part, percent: share + "%", "of every ৳100": "৳" + share }))
    : await rpc<Record<string, unknown>[]>("admin_overview_detail", { p_kind: card }), [card]);
  const rows: Record<string, unknown>[] = data ?? [];
  const cols = Object.keys(rows[0] ?? {}).filter((c) => c !== "user_id" && c !== "room_id");
  const show = (c: string, v: unknown, r: Record<string, unknown>) => {
    if (v === null || v === undefined || v === "") return "—";
    if (c === "user" && r.user_id) return <Link href={`/users/view/?id=${r.user_id}`}><b>{String(v)}</b></Link>;
    if (c === "at") return when(String(v));
    if (c === "bdt") return taka(Number(v));
    if (c === "coins" || c === "amount") return fmt(Number(v));
    return String(v);
  };
  return (
    <Modal title={title} onClose={onClose} wide>
      {loading || err ? <Loading err={err} /> : !rows.length ? <Empty>Nothing yet today</Empty> : (
        <div className="tw" style={{ maxHeight: 460 }}>
          <table>
            <thead><tr>{cols.map((c) => <th key={c}>{c === "at" ? "When" : c.replace(/_/g, " ")}</th>)}</tr></thead>
            <tbody>{rows.map((r, i) => <tr key={i}>{cols.map((c) => <td key={c}>{show(c, r[c], r)}</td>)}</tr>)}</tbody>
          </table>
        </div>
      )}
      {go && <div className="row end" style={{ marginTop: 12 }}><Link href={page}><button type="button" className="sm gold">Open the full page →</button></Link></div>}
    </Modal>
  );
}

export default function Overview() {
  const me = useMe()!;
  const router = useRouter();
  const k = roleKey(me);
  const [open, setOpen] = useState<Card | null>(null);
  const { data: o, loading, err } = useAsync(() => rpc<O>("admin_overview"));
  const hr = new Date().getHours();
  const greet = hr < 12 ? "Good morning" : hr < 17 ? "Good afternoon" : "Good evening";
  const quick: [ArtKey, string, string][] = ([["coinstack", "Approve top-ups", "/topups/"], ["coin", "Send coins", "/coins/"], ["megaphone", "Broadcast", "/broadcast/"], ["flag", "Open reports", "/reports/"], ["shieldfam", "Recruit staff", "/staff/"]] as [ArtKey, string, string][]).filter((q) => canOpen(k, q[2]));
  if (loading || err || !o) return <Loading err={err} />;

  const days = o.days ?? [];
  const money = o.days !== null;
  const today = days[days.length - 1]?.bdt ?? 0, yesterday = days[days.length - 2]?.bdt ?? 0;
  const kpis: { id: Card; l: string; v: string; d: string; up: boolean; art: ArtKey; spark?: number[] }[] = [
    ...(money ? [{ id: "revenue" as Card, l: "REVENUE TODAY", v: taka(today), d: vs(today, yesterday), up: today >= yesterday, art: "cash" as ArtKey, spark: days.map((x) => Number(x.bdt)) }] : []),
    { id: "topups" as Card, l: "TOP-UPS TODAY", v: short(o.topup_coins) + " coins", d: vs(o.topup_coins, o.topup_coins_yesterday), up: o.topup_coins >= o.topup_coins_yesterday, art: "coinstack", spark: o.hours?.slice(0, hr + 1) },
    { id: "online" as Card, l: "ONLINE NOW", v: String(o.online), d: `${o.live_rooms} live rooms`, up: true, art: "group" },
    { id: "new_users" as Card, l: "NEW USERS", v: String(o.new_users), d: `${o.new_users - o.new_users_yesterday >= 0 ? "+" : ""}${o.new_users - o.new_users_yesterday} vs yesterday`, up: o.new_users >= o.new_users_yesterday, art: "handshake" },
    ...(k === "superadmin" ? [{ id: "margin" as Card, l: "PROFIT MARGIN", v: "41%", d: "Plan, not measured yet", up: true, art: "target" as ArtKey }] : []),
    { id: "reports" as Card, l: "OPEN REPORTS", v: String(o.open_reports), d: `${o.appeals} appeals waiting`, up: false, art: "flag" },
  ];

  const W = 640, H = 200, mx = Math.max(1, ...days.map((d) => Number(d.bdt))) * 1.1;
  const pts = days.map((d, i) => [i * (W / Math.max(1, days.length - 1)), H - (Number(d.bdt) / mx) * H]);
  const line = pts.map((p, i) => (i ? "L" : "M") + p[0].toFixed(1) + " " + p[1].toFixed(1)).join(" ");
  let acc = 0;
  const donut = SPLIT.map(([n, v, c]) => {
    const a0 = (acc / 100) * Math.PI * 2, a1 = ((acc + v) / 100) * Math.PI * 2;
    acc += v;
    const at = (a: number) => [90 + 70 * Math.sin(a), 90 - 70 * Math.cos(a)];
    const [x0, y0] = at(a0), [x1, y1] = at(a1);
    return <path key={n} d={`M${x0} ${y0} A70 70 0 ${v > 50 ? 1 : 0} 1 ${x1} ${y1}`} stroke={c} strokeWidth="22" fill="none" />;
  });

  const attention: [ArtKey, string, string, string][] = ([
    [ "coinstack", `${o.topups_waiting} top-ups waiting`, "Check the payment, then approve", "/orders/", o.topups_waiting ],
    [ "flag", `${o.open_reports} open reports`, "Abuse, spam, fake agent", "/reports/", o.open_reports ],
    [ "cash", `${o.payouts_waiting} payouts waiting`, "Hosts, referral", "/finance/", o.payouts_waiting ],
    [ "gavel", `${o.appeals} ban appeals`, "Keep or lift", "/reports/", o.appeals ],
  ] as [ArtKey, string, string, string, number][]).filter((x) => x[4] > 0 && canOpen(k, x[3])).map(([a, t, s, g]) => [a, t, s, g]);

  const amax = Math.max(1, ...o.agents.map((a) => Number(a.coins)));
  const from = Math.max(0, hr - 11);
  const hours = Array.from({ length: 12 }, (_, i) => from + i);
  const hmax = Math.max(1, ...(o.hours ?? [0]));
  const peak = (o.hours ?? []).indexOf(hmax);
  const h12 = (h: number) => `${h % 12 || 12}${h < 12 ? "am" : "pm"}`;

  return (
    <div>
      <div className="card hello tilt">
        <div>
          <h2>{greet}, {me.username} 👋</h2>
          <p>{attention.length ? "Adda is busy today. Here is what needs you first." : "All clear. Nothing is waiting for you."}</p>
          <div className="qa">{quick.map(([a, t, g]) => <button type="button" key={g} onClick={() => router.push(g)}><img src={A[a]} alt="" />{t}</button>)}</div>
        </div>
        <img className="hero" src={A.trophycup} alt="" />
      </div>
      <div className="kpis">
        {kpis.map((x, i) => (
          <div key={x.l} className="card kpi tilt" style={{ ["--i" as string]: i + 1, cursor: "pointer" }} role="button" tabIndex={0} title="See details"
            onClick={() => setOpen(x.id)} onKeyDown={(e) => (e.key === "Enter" || e.key === " ") && setOpen(x.id)}>
            <img src={A[x.art]} alt="" /><small>{x.l}</small><b>{x.v}</b><span className={"d " + (x.up ? "up" : "dn")}>{x.d}</span>
            {x.spark && <Spark a={x.spark} c={x.up ? "#7ff0cf" : "#ff8aa5"} />}
          </div>
        ))}
      </div>

      {open && <Details card={open} go={canOpen(k, PAGES[open][1])} onClose={() => setOpen(null)} />}

      {money && (
        <div className="g2">
          <div className="card">
            <h3>Revenue · last 14 days <small>{taka(days.reduce((a, d) => a + Number(d.bdt), 0))}</small></h3>
            <svg viewBox={`0 0 ${W} ${H + 20}`} style={{ width: "100%", height: "auto" }}>
              <defs><linearGradient id="ar" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#ffd98a" stopOpacity=".55" /><stop offset="1" stopColor="#ffd98a" stopOpacity="0" /></linearGradient></defs>
              {[0, 1, 2, 3].map((i) => <line key={i} x1="0" x2={W} y1={(i * H) / 3} y2={(i * H) / 3} stroke="#ffffff12" />)}
              <path d={`${line} L${W} ${H} L0 ${H}Z`} fill="url(#ar)" />
              <path d={line} fill="none" stroke="#ffd98a" strokeWidth="3" strokeLinecap="round" style={{ filter: "drop-shadow(0 0 6px #ffd98a)" }} />
              {pts.map((p, i) => (i % 2 === 0 ? <text key={i} x={p[0]} y={H + 16} textAnchor={i ? "middle" : "start"}>{new Date(days[i].day).toLocaleDateString("en-GB", { day: "numeric", month: "short" })}</text> : null))}
              {pts.length > 0 && <circle cx={pts[pts.length - 1][0]} cy={pts[pts.length - 1][1]} r="6" fill="#fff" stroke="#ffd98a" strokeWidth="3" />}
            </svg>
          </div>
          <div className="card">
            <h3>Where each ৳100 goes <small>plan</small></h3>
            {k === "superadmin" || k === "admin" ? (
              <div className="row" style={{ alignItems: "center", flexWrap: "nowrap" }}>
                <svg viewBox="0 0 180 180" style={{ width: 150, flex: "none" }}>{donut}<text x="90" y="86" textAnchor="middle" style={{ font: "700 22px Cinzel", fill: "#ffd98a" }}>41%</text><text x="90" y="104" textAnchor="middle">profit</text></svg>
                <div className="list" style={{ flex: 1, minWidth: 0 }}>{SPLIT.map(([n, v, c]) => <div key={n} style={{ padding: "4px 0" }}><i style={{ width: 10, height: 10, borderRadius: 3, background: c, flex: "none" }} /><span className="t" style={{ fontSize: 12 }}>{n}</span><b style={{ fontSize: 12 }}>{v}%</b></div>)}</div>
              </div>
            ) : (
              <div className="denied" style={{ padding: 20 }}><img src={A.lock} alt="" style={{ width: 70, height: 70 }} /><small className="muted">Profit split is for Super Admin and Admin</small></div>
            )}
          </div>
        </div>
      )}

      <div className="g2e">
        <div className="card">
          <h3>Top agents this week</h3>
          {o.agents.length ? (
            <div className="list">{o.agents.map((a) => (
              <div key={a.name}><img src={A.chest} alt="" /><div className="t"><b>{a.name}</b><div className="meter"><i style={{ width: `${(Number(a.coins) / amax) * 100}%` }} /></div></div><b style={{ color: "var(--gold)" }}>{short(a.coins)}</b></div>
            ))}</div>
          ) : <div className="empty"><img src={A.chest} alt="" />No agent sales this week</div>}
        </div>
        <div className="card">
          <h3>Needs your attention <span className="help" data-tip="Only things your role can act on show up here.">?</span></h3>
          {attention.length ? (
            <div className="list">{attention.map(([a, t, s, g]) => (
              <div key={t}><img src={A[a]} alt="" /><div className="t"><b>{t}</b><small>{s}</small></div><button type="button" className="btn ghost" onClick={() => router.push(g)}>Open</button></div>
            ))}</div>
          ) : <div className="empty"><img src={A.star} alt="" />Nothing waiting</div>}
        </div>
      </div>

      <div className="g2e">
        <div className="card">
          <h3><span className="dot" /> Live activity</h3>
          {o.feed.length ? (
            <div className="feed">{o.feed.map((f, i) => (
              <div key={i}><img src={face(f)} alt="" /><span><b>{f.username}</b> {f.what}</span><small>{/^\d+$/.test(f.v) ? short(f.v) : f.v} · {ago(f.at)}</small></div>
            ))}</div>
          ) : <div className="empty">Nothing yet</div>}
        </div>
        <div className="card">
          <h3>Top-ups by hour · today <small>{peak >= 0 && o.hours[peak] > 0 ? `peak ${h12(peak)}` : "none yet"}</small></h3>
          <div className="bars3d" style={{ marginBottom: 22 }}>
            {hours.map((h, i) => <div key={h} style={{ height: `${Math.max(4, ((o.hours?.[h] ?? 0) / hmax) * 100)}%`, ["--i" as string]: i }} className={h === peak && o.hours[h] > 0 ? "hot" : ""} title={`${o.hours?.[h] ?? 0} top-ups`}><span>{h12(h)}</span></div>)}
          </div>
        </div>
      </div>
      {k === "superadmin" && <VoiceMinutes />}
      {!money && <div style={{ marginTop: 14 }}><LockTag>Revenue figures are for Super Admin, Admin and Superintendent</LockTag></div>}
    </div>
  );
}

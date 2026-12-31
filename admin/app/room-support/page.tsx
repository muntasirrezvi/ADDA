"use client";
// Room Support closing: every Sunday check last week's targets and partners, then send or reject.
import { useState } from "react";
import { useAsk } from "@/components/kit";
import { exact, fmt, rpc } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Modal, Page, useAsync } from "@/components/ui";

type Person = { username: string; public_id: number; amount: number };
type Row = {
  room_id: number; room: string; week: string; users: number; coins: number; level: number; owner: Person; n: number; each: number;
  partners: Person[]; settled_at: string | null; rejected: string | null; sent: number;
};
type Data = { week: string; pending: Row[]; done: Row[]; running: { room_id: number; room: string; users: number; coins: number; level: number }[] };

const span = (week: string) => {
  const d = new Date(week + "T00:00:00Z");
  const f = (x: Date) => x.toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "UTC" });
  return `${f(d)} – ${f(new Date(d.getTime() + 6 * 86400000))}`;
};
const total = (r: Row) => r.owner.amount + r.partners.reduce((s, p) => s + p.amount, 0);

export default function RoomSupport() {
  const me = useMe();
  const run = useRun();
  const ask = useAsk();
  const boss = !!me?.is_owner && me.role === "admin";
  const [tab, setTab] = useState<"pending" | "done" | "running">("pending");
  const [no, setNo] = useState<Row | null>(null);
  const [why, setWhy] = useState("");
  const { data, loading, err, reload } = useAsync(() => rpc<Data>("admin_room_support"));

  const send = (r: Row) => ask(`Send ${exact(total(r))} coins?`, `${r.room}: owner and ${r.partners.length} partner(s). This cannot be undone.`, "coin",
    () => run(async () => { await rpc("admin_room_support_pay", { p_room: r.room_id, p_week: r.week }); reload(); }, "Rewards sent"));

  const card = (r: Row) => (
    <div key={r.room_id + r.week} className="card">
      <div className="row">
        <b style={{ fontSize: 15 }}>{r.room} <span className="muted sm">#{r.room_id}</span></b>
        <span style={{ marginLeft: "auto" }}><Badge tone="gold">Level {r.level}</Badge></span>
      </div>
      <div className="muted sm">{span(r.week)} · {r.users} visitors · {fmt(r.coins)} room coins</div>
      <div style={{ marginTop: 10 }}>
        <div className="row"><span>Owner: <b>{r.owner.username}</b> <span className="muted sm">ID {r.owner.public_id}</span></span><b style={{ marginLeft: "auto" }}>{exact(r.owner.amount)}</b></div>
        {r.partners.map((p) => (
          <div key={p.public_id} className="row"><span>Partner: <b>{p.username}</b> <span className="muted sm">ID {p.public_id}</span></span><b style={{ marginLeft: "auto" }}>{exact(p.amount)}</b></div>
        ))}
        {r.partners.length < r.n && <div className="muted sm">{r.partners.length ? `${r.partners.length} of ${r.n} partners chosen` : `No partner chosen yet (up to ${r.n}, ${exact(r.each)} each)`}</div>}
      </div>
      {r.settled_at ? (
        <div style={{ marginTop: 10 }}>{r.rejected ? <Badge tone="red">Rejected: {r.rejected}</Badge> : <Badge tone="green">Sent {exact(r.sent)}</Badge>}</div>
      ) : boss ? (
        <div className="acts" style={{ marginTop: 10 }}>
          <button type="button" className="btn green" onClick={() => send(r)}>Send {exact(total(r))}</button>
          <button type="button" className="btn red" onClick={() => { setNo(r); setWhy(""); }}>Reject</button>
        </div>
      ) : <div className="muted sm" style={{ marginTop: 10 }}>Waiting for the Super Admin</div>}
    </div>
  );

  return (
    <Page title="Room support" sub="A week runs Sunday to Saturday. Every Sunday check the targets and partners, then send the coins.">
      <div className="tabs">
        {(["pending", "done", "running"] as const).map((t) => (
          <button key={t} className={"sm" + (t === tab ? " on" : "")} onClick={() => setTab(t)}>
            {t === "pending" ? `To pay${data ? ` (${data.pending.length})` : ""}` : t === "done" ? "Closed" : "This week"}
          </button>
        ))}
      </div>
      {loading || err || !data ? <Loading err={err} /> : tab === "running" ? (
        !data.running.length ? <Empty>No room activity this week</Empty> : (
          <div className="g3">
            {data.running.map((r) => (
              <div key={r.room_id} className="card">
                <b>{r.room} <span className="muted sm">#{r.room_id}</span></b>
                <div className="muted sm">{r.users} visitors · {fmt(r.coins)} room coins · {r.level ? `Level ${r.level}` : "no level yet"}</div>
              </div>
            ))}
          </div>
        )
      ) : !data[tab].length ? <Empty>{tab === "pending" ? "Nothing to pay" : "No closed weeks yet"}</Empty> : <div className="g3">{data[tab].map(card)}</div>}
      {no && (
        <Modal title={`Reject ${no.room}`} onClose={() => setNo(null)}>
          <form className="form" onSubmit={(e) => { e.preventDefault(); run(async () => { await rpc("admin_room_support_reject", { p_room: no.room_id, p_week: no.week, p_reason: why }); setNo(null); reload(); }, "Rejected"); }}>
            <Field label="Reason"><input value={why} required maxLength={120} onChange={(e) => setWhy(e.target.value)} /></Field>
            <div className="row end"><button type="button" className="ghost" onClick={() => setNo(null)}>Cancel</button><button className="gold">Reject</button></div>
          </form>
        </Modal>
      )}
    </Page>
  );
}

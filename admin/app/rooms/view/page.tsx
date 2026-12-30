"use client";
// Everything about one room, and what staff can change in it.
import Link from "next/link";
import { Suspense, useState } from "react";
import { useSearchParams } from "next/navigation";
import { face, short, useAsk } from "@/components/kit";
import { fmt, rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Page, useAsync } from "@/components/ui";

type Who = { id: string; username: string; public_id: number; avatar_url: string | null; avatar_preset: number | null };
type Detail = {
  room: { id: number; name: string; topic: string | null; language: string | null; region: string | null; announcement: string | null; welcome: string | null;
    status: string; featured: boolean; seats: number; mics: number; mic_mode: string; locked: boolean; has_password: boolean; bg_url: string | null;
    theme: string; listeners: number; created_at: string };
  owner: Who | null;
  stats: { followers: number; members: number; messages: number; gift_coins_today: number; gift_coins_all: number };
  rocket: { level: number; fuel: number; launched: number; target: number } | null;
  people: Who[]; admins: Who[]; banned: Who[]; super_mic: Who | null;
  seats: { seat: number; locked: boolean; muted: boolean; user: Who | null }[];
  top_gifters: { user: Who | null; coins: number }[];
  gifts: { id: number; sender: string; receiver: string | null; gift: string; qty: number; total: number; created_at: string }[];
  chat: { id: number; username: string; public_id: number; kind: string; body: string | null; media_url: string | null; created_at: string }[];
};

export default function RoomViewPage() {
  return <Suspense fallback={<Page title="Room"><Loading /></Page>}><RoomView /></Suspense>;
}

function Person({ p, children }: { p: Who; children?: React.ReactNode }) {
  return (
    <div className="row" style={{ gap: 10, alignItems: "center", justifyContent: "space-between" }}>
      <Link href={`/users/view/?id=${p.id}`} className="who">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={face(p)} alt="" /><div><b>{p.username}</b><small>ID {p.public_id}</small></div>
      </Link>
      <div className="row" style={{ gap: 6 }}>{children}</div>
    </div>
  );
}

function RoomView() {
  const id = Number(useSearchParams().get("id") ?? 0);
  const run = useRun();
  const ask = useAsk();
  const [uid, setUid] = useState("");
  const [form, setForm] = useState<{ name: string; topic: string; announcement: string; welcome: string } | null>(null);
  const { data, loading, err, reload } = useAsync(() => rpc<Detail>("admin_room_detail", { p_room: id }), [id]);
  if (!id) return <Page title="Room"><Empty>No room selected</Empty></Page>;
  if ((loading && !data) || err || !data) return <Page title="Room"><Loading err={err} /></Page>;
  const r = data.room;
  const f = form ?? { name: r.name, topic: r.topic ?? "", announcement: r.announcement ?? "", welcome: r.welcome ?? "" };
  const act = (action: string, args: Record<string, unknown>, ok: string) => run(async () => { await rpc("admin_room_manage", { p_room: id, p_action: action, p_args: args }); reload(); }, ok);
  const status = (s: string, ok: string) => run(async () => { await rpc("admin_update_room", { p_room: id, p_patch: { status: s } }); reload(); }, ok);
  const taken = data.seats.filter((s) => s.user).length;

  return (
    <Page title={r.name} sub={`Room #${r.id} · created ${when(r.created_at)}`} actions={<Link href="/rooms/"><button className="ghost sm">← All rooms</button></Link>}>
      <div className="row mb" style={{ gap: 6, flexWrap: "wrap" }}>
        <Badge tone={r.status === "open" ? "green" : "red"}>{r.status}</Badge>
        {r.featured && <Badge tone="gold">pinned on Home</Badge>}
        {r.has_password && <Badge>password locked</Badge>}
        <Badge tone="dim">{data.people.length} in the room now</Badge>
        <span style={{ marginLeft: "auto" }} />
        <button className="sm ghost" onClick={() => reload()}>Refresh</button>
        <button className="sm" onClick={() => run(async () => { await rpc("admin_update_room", { p_room: id, p_patch: { featured: !r.featured } }); reload(); }, r.featured ? "Removed from Home" : "Pinned on Home")}>{r.featured ? "Unpin" : "Pin on Home"}</button>
        {r.status !== "open" && <button className="sm" onClick={() => status("open", "Room opened")}>Open room</button>}
        {r.status !== "suspended" && <button className="sm red" onClick={() => ask(`Suspend ${r.name}?`, "It disappears from the app and nobody can join.", "warn", () => status("suspended", "Room suspended"))}>Suspend</button>}
        {r.status === "open" && <button className="sm red" onClick={() => ask(`Close ${r.name}?`, "Nobody can join it until it is opened again.", "warn", () => status("closed", "Room closed"))}>Close</button>}
      </div>

      <div className="grid g4 mb">
        {([["Gift coins today", data.stats.gift_coins_today], ["Gift coins all time", data.stats.gift_coins_all], ["Followers", data.stats.followers], ["Members", data.stats.members]] as const).map(([k, v]) => (
          <div key={k} className="card stat"><div className="k">{k}</div><div className="v" style={{ fontSize: 22 }}>{short(v)}</div></div>
        ))}
      </div>

      <div className="grid g2 mb">
        <div className="card">
          <h3 className="mb">Room details</h3>
          <form className="form" onSubmit={(e) => { e.preventDefault(); act("text", f, "Room updated"); setForm(null); }}>
            <Field label="Room name"><input value={f.name} maxLength={30} onChange={(e) => setForm({ ...f, name: e.target.value })} /></Field>
            <Field label="Topic"><input value={f.topic} maxLength={60} onChange={(e) => setForm({ ...f, topic: e.target.value })} /></Field>
            <Field label="Notice"><input value={f.announcement} maxLength={120} onChange={(e) => setForm({ ...f, announcement: e.target.value })} /></Field>
            <Field label="Welcome message"><input value={f.welcome} maxLength={120} onChange={(e) => setForm({ ...f, welcome: e.target.value })} /></Field>
            <div className="row end"><button className="gold" disabled={!form}>Save</button></div>
          </form>
          <dl className="kv" style={{ marginTop: 12 }}>
            <dt>Seats</dt><dd>{taken} taken of {data.seats.length || r.seats}</dd>
            <dt>Mic mode</dt><dd>{r.mic_mode === "apply" ? "ask to speak" : "free"}</dd>
            <dt>Language</dt><dd>{r.language || "—"} {r.region ? `· ${r.region}` : ""}</dd>
            <dt>Theme</dt><dd>{r.theme}</dd>
            <dt>Chat messages</dt><dd>{fmt(data.stats.messages)}</dd>
            <dt>Rocket today</dt><dd>{data.rocket ? `level ${data.rocket.level} · ${short(data.rocket.fuel)} of ${short(data.rocket.target)} · launched ${data.rocket.launched}` : "not started"}</dd>
            <dt>Password</dt><dd>{r.has_password ? <button className="sm ghost" onClick={() => ask("Remove the room password?", "Anyone will be able to join.", "warn", () => act("remove_password", {}, "Password removed"))}>Remove password</button> : "none"}</dd>
            <dt>Own background</dt><dd>{r.bg_url ? <><a href={r.bg_url} target="_blank">view</a> <button className="sm ghost" onClick={() => ask("Remove this background?", "The room goes back to its theme.", "warn", () => act("remove_background", {}, "Background removed"))}>Remove</button></> : "none"}</dd>
          </dl>
        </div>

        <div className="grid" style={{ alignContent: "start" }}>
          <div className="card form">
            <h3>Owner</h3>
            {data.owner ? <Person p={data.owner} /> : <div className="muted sm">No owner</div>}
          </div>
          <div className="card form">
            <h3>Room admins ({data.admins.length})</h3>
            {data.admins.map((p) => <Person key={p.id} p={p}><button className="sm ghost" onClick={() => act("admin", { public_id: p.public_id, on: false }, "Admin removed")}>Remove</button></Person>)}
            {!data.admins.length && <div className="muted sm">No admins.</div>}
            <div className="row">
              <input placeholder="User ID" inputMode="numeric" value={uid} onChange={(e) => setUid(e.target.value.replace(/\D/g, ""))} style={{ flex: 1 }} />
              <button className="sm" disabled={!uid} onClick={() => { act("admin", { public_id: Number(uid), on: true }, "Admin added"); setUid(""); }}>Make admin</button>
              <button className="sm red" disabled={!uid} onClick={() => ask(`Ban ID ${uid} from this room?`, "They leave their seat and cannot come back.", "warn", () => { act("ban", { public_id: Number(uid), on: true }, "Banned from the room"); setUid(""); })}>Ban</button>
            </div>
          </div>
          {data.banned.length > 0 && (
            <div className="card form">
              <h3>Banned from this room ({data.banned.length})</h3>
              {data.banned.map((p) => <Person key={p.id} p={p}><button className="sm ghost" onClick={() => act("ban", { public_id: p.public_id, on: false }, "Ban removed")}>Unban</button></Person>)}
            </div>
          )}
          <div className="card form">
            <h3>In the room now ({data.people.length})</h3>
            {data.people.map((p) => <Person key={p.id} p={p}>{p.id !== data.owner?.id && <button className="sm ghost" onClick={() => ask(`Ban ${p.username} from this room?`, "They cannot come back until unbanned.", "warn", () => act("ban", { public_id: p.public_id, on: true }, "Banned from the room"))}>Ban</button>}</Person>)}
            {!data.people.length && <div className="muted sm">Nobody right now.</div>}
          </div>
        </div>
      </div>

      <h3 className="mb">Seats</h3>
      <div className="card tw mb">
        <table>
          <thead><tr><th>Seat</th><th>Who</th><th>State</th><th></th></tr></thead>
          <tbody>
            {data.super_mic && <tr><td>Super Mic</td><td><Person p={data.super_mic} /></td><td>—</td><td><button className="sm ghost" onClick={() => act("seat_remove", { seat: 99 }, "Removed from Super Mic")}>Remove</button></td></tr>}
            {data.seats.map((s) => (
              <tr key={s.seat}>
                <td>{s.seat === 0 ? "Host" : `No.${s.seat}`}</td>
                <td>{s.user ? <Person p={s.user} /> : <span className="muted">empty</span>}</td>
                <td>{s.locked ? <Badge tone="red">locked</Badge> : s.muted ? <Badge tone="dim">muted</Badge> : s.user ? <Badge tone="green">on mic</Badge> : "open"}</td>
                <td>
                  <div className="row" style={{ gap: 6, justifyContent: "flex-end" }}>
                    {s.user && <button className="sm ghost" onClick={() => act("seat_mute", { seat: s.seat, on: !s.muted }, s.muted ? "Unmuted" : "Muted")}>{s.muted ? "Unmute" : "Mute"}</button>}
                    {s.user && <button className="sm ghost" onClick={() => act("seat_remove", { seat: s.seat }, "Removed from the seat")}>Remove</button>}
                    <button className="sm ghost" onClick={() => act("seat_lock", { seat: s.seat, on: !s.locked }, s.locked ? "Seat unlocked" : "Seat locked")}>{s.locked ? "Unlock" : "Lock"}</button>
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="grid g2 mb">
        <div className="card form">
          <h3>Top gifters</h3>
          {data.top_gifters.map((g, i) => g.user && <Person key={i} p={g.user}><b style={{ color: "var(--gold)" }}>{short(g.coins)}</b></Person>)}
          {!data.top_gifters.length && <div className="muted sm">No gifts yet.</div>}
        </div>
        <div className="card tw" style={{ maxHeight: 460 }}>
          <h3 className="mb">Latest gifts</h3>
          {data.gifts.length ? (
            <table>
              <thead><tr><th>From</th><th>To</th><th>Gift</th><th>Coins</th><th>When</th></tr></thead>
              <tbody>{data.gifts.map((g) => <tr key={g.id}><td>{g.sender}</td><td>{g.receiver ?? "—"}</td><td>{g.gift} ×{g.qty}</td><td>{fmt(g.total)}</td><td className="sm">{when(g.created_at)}</td></tr>)}</tbody>
            </table>
          ) : <div className="muted sm">No gifts yet.</div>}
        </div>
      </div>

      <div className="row mb" style={{ justifyContent: "space-between" }}>
        <h3>Chat</h3>
        {data.chat.length > 0 && <button className="sm red" onClick={() => ask("Clear the whole chat?", "Every message in this room is deleted for good.", "warn", () => act("clear_chat", {}, "Chat cleared"))}>Clear chat</button>}
      </div>
      <div className="card tw" style={{ maxHeight: 460 }}>
        {data.chat.length ? (
          <table><tbody>{data.chat.map((m) => (
            <tr key={m.id}>
              <td><b>{m.username}</b> <small className="muted">ID {m.public_id}</small></td>
              <td>{m.body} {m.media_url && <a href={m.media_url} target="_blank">attachment</a>}</td>
              <td className="sm">{when(m.created_at)}</td>
              <td><button className="sm ghost" onClick={() => act("delete_message", { id: m.id }, "Message deleted")}>Delete</button></td>
            </tr>
          ))}</tbody></table>
        ) : <div className="muted sm">No messages.</div>}
      </div>
    </Page>
  );
}

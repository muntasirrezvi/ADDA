"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Modal, Page, useAsync } from "@/components/ui";

type T = { id: number; subject: string; category: string; status: string; created_at: string; updated_at: string; vip: boolean; last: string | null; count: number;
  user: { id: string; username: string; public_id: number } };
type Msg = { id: number; body: string; staff: boolean; created_at: string; by: string; staff_name: string | null };
type Thread = { ticket: { id: number; subject: string; category: string; status: string; created_at: string; user: { username: string; public_id: number; vip: boolean } }; messages: Msg[] };

const TABS: [string, string][] = [["open", "Waiting for us"], ["pending", "Replied (waiting for user)"], ["solved", "Solved"]];

export default function Support() {
  const [status, setStatus] = useState("open");
  const [open, setOpen] = useState<number | null>(null);
  const { data, loading, err, reload } = useAsync(() => rpc<T[]>("admin_tickets", { p_status: status }), [status]);
  return (
    <Page title="Support tickets" sub="Questions and problems from users. VIP people are listed first, then whoever has waited longest. Your reply reaches them as a notification, signed “Adda Support”.">
      <div className="tabs">{TABS.map(([s, l]) => <button key={s} className={"sm" + (s === status ? " on" : "")} onClick={() => setStatus(s)}>{l}</button>)}</div>
      {loading || err ? <Loading err={err} /> : !data?.length ? <Empty>No tickets</Empty> : (
        <div className="card tw">
          <table>
            <thead><tr><th>#</th><th>From</th><th>Title</th><th>Type</th><th>Last message</th><th>Updated</th></tr></thead>
            <tbody>{data.map((t) => (
              <tr key={t.id} onClick={() => setOpen(t.id)} style={{ cursor: "pointer" }}>
                <td className="sm">{t.id}</td>
                <td>{t.user.username} <span className="muted sm">({t.user.public_id})</span> {t.vip && <Badge tone="gold">VIP</Badge>}</td>
                <td><b>{t.subject}</b></td>
                <td className="sm">{t.category}</td>
                <td className="sm muted" style={{ maxWidth: 320, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{t.last}</td>
                <td className="sm">{when(t.updated_at)}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      {open !== null && <TicketModal id={open} onClose={() => { setOpen(null); reload(); }} />}
    </Page>
  );
}

function TicketModal({ id, onClose }: { id: number; onClose: () => void }) {
  const run = useRun();
  const [text, setText] = useState("");
  const th = useAsync(() => rpc<Thread>("ticket_thread", { p_ticket: id }), [id]);
  const send = (status: string) => run(async () => {
    await rpc("admin_ticket_reply", { p_ticket: id, p_body: text, p_status: status });
    setText("");
    if (status === "solved") onClose(); else th.reload();
  }, status === "solved" ? "Ticket solved" : "Reply sent");
  const t = th.data?.ticket;
  return (
    <Modal title={t ? `#${t.id} · ${t.subject}` : "Ticket"} onClose={onClose} wide>
      {th.loading || th.err || !th.data ? <Loading err={th.err} /> : (
        <div className="form">
          <div className="row sm muted">{t?.user.username} ({t?.user.public_id}) {t?.user.vip && <Badge tone="gold">VIP</Badge>} · {t?.category} · {t?.status} · opened {when(t?.created_at)}</div>
          <div className="col" style={{ maxHeight: 380, overflow: "auto", gap: 10 }}>
            {th.data.messages.map((m) => (
              <div key={m.id} style={{ alignSelf: m.staff ? "flex-end" : "flex-start", maxWidth: "80%", background: m.staff ? "#3a2e17" : "var(--bg)", border: "1px solid var(--line)", borderRadius: 12, padding: "8px 12px" }}>
                <div className="sm muted">{m.staff ? `Support (${m.staff_name ?? "staff"})` : m.by} · {when(m.created_at)}</div>
                <div style={{ whiteSpace: "pre-wrap" }}>{m.body}</div>
              </div>
            ))}
          </div>
          <textarea rows={3} placeholder="Write a reply…" value={text} onChange={(e) => setText(e.target.value)} />
          <div className="row end">
            <button className="ghost sm" onClick={() => send("solved")}>{text.trim() ? "Reply & solve" : "Mark solved"}</button>
            <button className="gold sm" disabled={!text.trim()} onClick={() => send("pending")}>Send reply</button>
          </div>
        </div>
      )}
    </Modal>
  );
}

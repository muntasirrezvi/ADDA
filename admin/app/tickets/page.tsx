"use client";
import { useState } from "react";
import { rpc, supabase, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { A } from "@/lib/art";
import { face } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

type T = { id: number; topic: string; body: string; status: string; reply: string | null; created_at: string;
  user: { username: string; public_id: number; avatar_url?: string | null; avatar_preset?: number | null } | null };

export default function Tickets() {
  const run = useRun();
  const [status, setStatus] = useState("open");
  const [text, setText] = useState<Record<number, string>>({});
  const data = useAsync(async () => {
    const { data: rows, error } = await supabase.from("support_tickets").select("*, user:profiles!support_tickets_user_id_fkey(username, public_id, avatar_url, avatar_preset)").eq("status", status).order("id", { ascending: status !== "open" ? false : true }).limit(200);
    if (error) throw error;
    return rows as unknown as T[];
  }, [status]);
  const send = (t: T, close: boolean) => run(async () => { await rpc("admin_ticket_reply", { p_id: t.id, p_reply: text[t.id] ?? "", p_close: close }); data.reload(); }, close ? "Closed" : "Reply sent");

  return (
    <div className="card">
      <h3>Support messages</h3>
      <div className="tabs">{[["open", "Open"], ["answered", "Answered"], ["closed", "Closed"]].map(([s, l]) => <button type="button" key={s} className="btn ghost" style={s === status ? { borderColor: "var(--gold)", color: "var(--gold)" } : undefined} onClick={() => setStatus(s)}>{l}</button>)}</div>
      {data.loading || data.err ? <Loading err={data.err} /> : !data.data?.length ? <div className="empty"><img src={A.headset} alt="" />No messages here</div> : (
        <div className="list">{data.data.map((t) => (
          <div key={t.id} style={{ flexWrap: "wrap" }}>
            <img src={face(t.user ?? {})} alt="" style={{ borderRadius: "50%" }} />
            <div className="t" style={{ minWidth: 180 }}><b>{t.topic} · {t.user?.username} · ID {t.user?.public_id}</b><small>{t.body}</small><small>{when(t.created_at)}</small>{t.reply && <small>Reply: {t.reply}</small>}</div>
            {status !== "closed" && (
              <div className="acts" style={{ flex: "1 1 100%" }}>
                <input aria-label="Reply" placeholder="Write a reply" value={text[t.id] ?? ""} onChange={(e) => setText({ ...text, [t.id]: e.target.value })} style={{ flex: 1, minWidth: 160 }} />
                <button type="button" className="btn gold" disabled={!(text[t.id] ?? "").trim()} onClick={() => send(t, false)}>Send</button>
                <button type="button" className="btn ghost" onClick={() => send(t, true)}>Close</button>
              </div>
            )}
          </div>
        ))}</div>
      )}
    </div>
  );
}

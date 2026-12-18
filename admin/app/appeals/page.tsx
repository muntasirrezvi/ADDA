"use client";
import { useState } from "react";
import { rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type A = { id: number; status: string; message: string; admin_note: string | null; created_at: string; reviewed_at: string | null; reason: string | null; reviewer: string | null;
  user: { id: string; username: string; public_id: number; banned_until: string | null } };

const LABEL: Record<string, string> = { open: "Waiting", approved: "Approved", rejected: "Rejected" };

export default function Appeals() {
  const run = useRun();
  const [status, setStatus] = useState("open");
  const [note, setNote] = useState<Record<number, string>>({});
  const { data, loading, err, reload } = useAsync(() => rpc<A[]>("admin_appeals", { p_status: status }), [status]);
  const decide = (id: number, s: string) => run(async () => { await rpc("admin_appeal_decide", { p_id: id, p_status: s, p_note: note[id] || null }); reload(); },
    s === "approved" ? "Approved — account active again" : s === "rejected" ? "Rejected" : "Marked as reviewing");
  return (
    <Page title="Ban appeals" sub="People whose account is restricted can ask for it to be lifted. Approve = the restriction ends at once. You can only decide for people below your own level.">
      <div className="tabs">{Object.keys(LABEL).map((s) => <button key={s} className={"sm" + (s === status ? " on" : "")} onClick={() => setStatus(s)}>{LABEL[s]}</button>)}</div>
      {loading || err ? <Loading err={err} /> : !data?.length ? <Empty>No appeals</Empty> : (
        <div className="grid g2">{data.map((a) => {
          const until = a.user.banned_until ? new Date(a.user.banned_until) : null;
          const forever = until && until.getFullYear() > new Date().getFullYear() + 50;
          return (
            <div key={a.id} className="card form">
              <div className="row" style={{ justifyContent: "space-between" }}>
                <div><b>{a.user.username}</b> <span className="muted">({a.user.public_id})</span></div>
                <Badge tone={a.status === "approved" ? "green" : a.status === "rejected" ? "red" : "gold"}>{a.status.replace("_", " ")}</Badge>
              </div>
              <dl className="kv sm" style={{ margin: 0 }}>
                <dt>Ban reason</dt><dd>{a.reason || "—"}</dd>
                <dt>Restricted until</dt><dd>{until ? (forever ? "Permanent" : when(a.user.banned_until)) : "Not restricted now"}</dd>
                <dt>Sent</dt><dd>{when(a.created_at)}</dd>
                {a.reviewer && <><dt>Decided by</dt><dd>{a.reviewer} · {when(a.reviewed_at)}</dd></>}
              </dl>
              <p style={{ margin: 0, whiteSpace: "pre-wrap" }}>{a.message}</p>
              {a.admin_note && <p className="muted sm" style={{ margin: 0 }}>Note: {a.admin_note}</p>}
              {(a.status === "submitted" || a.status === "under_review") && (
                <>
                  <input placeholder="Note to the person (optional)" value={note[a.id] ?? ""} onChange={(e) => setNote({ ...note, [a.id]: e.target.value })} />
                  <div className="row end">
                    {a.status === "submitted" && <button className="ghost sm" onClick={() => decide(a.id, "under_review")}>Reviewing</button>}
                    <button className="red sm" onClick={() => decide(a.id, "rejected")}>Reject</button>
                    <button className="green sm" onClick={() => decide(a.id, "approved")}>Approve & unban</button>
                  </div>
                </>
              )}
            </div>
          );
        })}</div>
      )}
    </Page>
  );
}

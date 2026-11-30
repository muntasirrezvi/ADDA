"use client";
import { rpc, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Loading, Page, useAsync } from "@/components/ui";

type Req = {
  id: number; kind: "referral_pay" | "salary_pay"; amount: number; note: string | null; status: "pending" | "approved" | "rejected";
  created_at: string; decided_at: string | null; requested_by: string | null; decided_by: string | null;
  payee: { username: string; public_id: number; verified: boolean; phone: string | null } | null;
};
const tk = (n: number) => "৳" + Number(n).toLocaleString(undefined, { maximumFractionDigits: 2 });

export default function Approvals() {
  const run = useRun();
  const me = useMe();
  const list = useAsync(() => rpc<Req[]>("admin_finance_requests"));
  const rows = list.data ?? [];
  const owner = me?.role === "admin";
  const decide = async (r: Req, ok: boolean) => {
    if (ok && !confirm(`Pay ${tk(r.amount)} to ${r.payee?.username}? Send the money first (bKash, Nagad…), then approve.`)) return;
    await rpc("admin_finance_decide", { p_id: r.id, p_approve: ok });
    list.reload();
  };
  return (
    <Page title="Payment approvals" sub="When a superintendent pays a big referral commission or weekly salary, it waits here for the owner. Nobody can approve a payment to themselves.">
      {list.loading ? <Loading err={list.err} /> : !rows.length ? <Empty>No payment requests</Empty> : (
        <div className="card tw">
          <table>
            <thead><tr><th>What</th><th>To</th><th>Phone</th><th>Amount</th><th>Asked by</th><th>When</th><th>Note</th><th>Status</th><th /></tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={r.id}>
                <td>{r.kind === "salary_pay" ? "Weekly salary" : "Referral commission"}</td>
                <td><b>{r.payee?.username ?? "—"}</b> <span className="muted sm">{r.payee?.public_id}</span></td>
                <td className="sm">{r.payee?.phone ?? "—"}</td>
                <td><b>{tk(r.amount)}</b></td>
                <td>{r.requested_by ?? "—"}</td>
                <td className="sm">{when(r.created_at)}</td>
                <td className="sm">{r.note ?? ""}</td>
                <td>{r.status === "pending" ? <Badge tone="gold">waiting</Badge> : r.status === "approved" ? <Badge tone="green">paid · {r.decided_by}</Badge> : <Badge tone="red">rejected</Badge>}</td>
                <td className="act">{r.status === "pending" && owner && (<>
                  <button className="gold sm" onClick={() => run(() => decide(r, true), "Approved and marked paid")}>Approve</button>{" "}
                  <button className="sm" onClick={() => run(() => decide(r, false), "Rejected")}>Reject</button>
                </>)}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

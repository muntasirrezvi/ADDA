"use client";
import { useState } from "react";
import Link from "next/link";
import { exact, rpc, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Modal, Page, useAsync } from "@/components/ui";

type H = {
  user_id: string; username: string; public_id: number; verified: boolean; status: string; agency_id: number | null; weekly_max_bdt: number;
  pay_method: string | null; pay_account: string | null; pay_name: string | null; joined_at: string; note: string | null;
  linked_to_me: boolean; shared_phone_accounts: number;
};
const METHOD: Record<string, string> = { bkash: "bKash", nagad: "Nagad", rocket: "Rocket", bank: "Bank" };

export default function Hosts() {
  const me = useMe();
  const owner = !!me?.is_owner;
  const run = useRun();
  const [status, setStatus] = useState("pending");
  const [edit, setEdit] = useState<H | null>(null);
  const { data, loading, err, reload } = useAsync(() => rpc<H[]>("admin_hosts", { p_status: status }), [status]);
  return (
    <Page title="Hosts" sub="Only approved hosts can withdraw. Approve only people whose ID is verified. The payout number is locked when you approve; only the owner can change it later.">
      <div className="tabs">{["pending", "active", "suspended", "rejected"].map((s) => <button key={s} className={"sm" + (s === status ? " on" : "")} onClick={() => setStatus(s)}>{s}</button>)}</div>
      {loading || err ? <Loading err={err} /> : !data?.length ? <Empty /> : (
        <div className="card tw"><table>
          <thead><tr><th>Host</th><th>Payout number</th><th>Weekly limit</th><th>Checks</th><th>Applied</th><th /></tr></thead>
          <tbody>{data.map((h) => (
            <tr key={h.user_id}>
              <td><Link href={`/users/view/?id=${h.user_id}`}><b style={{ color: "var(--gold)" }}>{h.username}</b></Link> <span className="muted sm">{h.public_id}</span>{h.note && <small className="muted">{h.note}</small>}</td>
              <td className="sm"><b>{METHOD[h.pay_method ?? ""] ?? h.pay_method}</b> {h.pay_account}{h.pay_name && <small className="muted">{h.pay_name}</small>}</td>
              <td>৳{exact(h.weekly_max_bdt)}</td>
              <td className="sm">
                <Badge tone={h.verified ? "green" : "red"}>{h.verified ? "ID verified" : "ID not verified"}</Badge>
                {h.shared_phone_accounts > 0 && <Badge tone="red">{h.shared_phone_accounts} other account(s) on same phone</Badge>}
                {h.linked_to_me && <Badge tone="red">linked to you</Badge>}
              </td>
              <td className="sm">{when(h.joined_at)}</td>
              <td className="act">
                {h.status === "pending" && <>
                  <button className="sm gold" onClick={() => run(async () => { await rpc("admin_host_decide", { p_user: h.user_id, p_approve: true }); reload(); }, "Host approved")}>Approve</button>
                  <button className="sm ghost danger" onClick={() => { const n = prompt("Reason (shown to them)"); if (n !== null) run(async () => { await rpc("admin_host_decide", { p_user: h.user_id, p_approve: false, p_note: n }); reload(); }, "Rejected"); }}>Reject</button></>}
                {h.status === "active" && <button className="sm ghost danger" onClick={() => { const n = prompt("Why suspend? Withdrawals and new withdrawable earnings stop."); if (n !== null) run(async () => { await rpc("admin_host_update", { p_user: h.user_id, p_status: "suspended", p_note: n }); reload(); }, "Suspended"); }}>Suspend</button>}
                {owner && <button className="sm ghost" onClick={() => setEdit({ ...h })}>Edit</button>}
              </td>
            </tr>
          ))}</tbody>
        </table></div>
      )}
      {edit && (
        <Modal title={`Edit host · ${edit.username}`} onClose={() => setEdit(null)}>
          <form className="form" onSubmit={(e) => { e.preventDefault(); run(async () => {
            await rpc("admin_host_update", { p_user: edit.user_id, p_status: edit.status, p_weekly_max: Number(edit.weekly_max_bdt), p_method: edit.pay_method, p_account: edit.pay_account, p_name: edit.pay_name });
            setEdit(null); reload();
          }, "Saved"); }}>
            <Field label="Status"><select value={edit.status} onChange={(e) => setEdit({ ...edit, status: e.target.value })}>{["active", "suspended", "rejected"].map((s) => <option key={s}>{s}</option>)}</select></Field>
            <Field label="Weekly limit (৳)"><input type="number" value={edit.weekly_max_bdt} onChange={(e) => setEdit({ ...edit, weekly_max_bdt: Number(e.target.value) })} /></Field>
            <Field label="Payout method"><select value={edit.pay_method ?? "bkash"} onChange={(e) => setEdit({ ...edit, pay_method: e.target.value })}>{Object.keys(METHOD).map((m) => <option key={m} value={m}>{METHOD[m]}</option>)}</select></Field>
            <Field label="Payout number" hint="Change only after the host proves the new number is theirs."><input value={edit.pay_account ?? ""} onChange={(e) => setEdit({ ...edit, pay_account: e.target.value })} /></Field>
            <Field label="Account holder name"><input value={edit.pay_name ?? ""} onChange={(e) => setEdit({ ...edit, pay_name: e.target.value })} /></Field>
            <div className="row end"><button className="gold">Save</button></div>
          </form>
        </Modal>
      )}
    </Page>
  );
}

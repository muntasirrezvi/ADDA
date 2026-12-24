"use client";
// Agents buying coin stock. The agent sends a request with the payment; the Super Admin approves it.
import { useState } from "react";
import { amount, fmt, rpc, supabase, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A } from "@/lib/art";
import { COINS_PER_TAKA, face, LockTag, short, taka, useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

type Req = { id: number; agent_id: string; coins: number; bdt: number; method: string; trx_id: string; status: string; created_at: string;
  agent: { username: string; public_id: number; avatar_url: string | null; avatar_preset: number | null } | null };
type Ag = { agent_id: string; username: string; display_name: string | null; coins: number; accepts_topups: boolean; waiting: number; approved_today: number; coins_today: number };

const discount = (coins: number, bdt: number) => Math.round((1 - bdt / (coins / COINS_PER_TAKA)) * 100);

export default function Stock() {
  const me = useMe()!;
  const run = useRun();
  const ask = useAsk();
  const k = roleKey(me);
  const agent = k === "agent";
  const [form, setForm] = useState({ coins: "", bdt: "", method: "bKash", trx: "" });
  const [sale, setSale] = useState("");
  const reqs = useAsync(async () => {
    let q = supabase.from("agent_stock_requests").select("*, agent:profiles!agent_stock_requests_agent_id_fkey(username, public_id, avatar_url, avatar_preset)").order("status", { ascending: false }).order("id", { ascending: false }).limit(50);
    if (agent) q = q.eq("agent_id", me.id);
    const { data, error } = await q;
    if (error) throw error;
    return data as unknown as Req[];
  });
  const agents = useAsync(() => rpc<Ag[]>("agent_overview"));
  const reload = () => { reqs.reload(); agents.reload(); };
  const decide = (r: Req, ok: boolean) => {
    const go = () => run(async () => { await rpc("admin_decide_stock_request", { p_id: r.id, p_ok: ok }); reload(); }, ok ? `${short(r.coins)} coins sent to ${r.agent?.username}` : "Rejected");
    if (ok) ask(`Release ${short(r.coins)} coins?`, `Only after ${taka(r.bdt)} with ${r.method} ${r.trx_id} is in your statement.`, "coinstack", go); else go();
  };
  const submit = () => run(async () => {
    await rpc("request_agent_stock", { p_coins: amount(form.coins, "Coins"), p_bdt: Number(form.bdt), p_method: form.method, p_trx: form.trx });
    setForm({ coins: "", bdt: "", method: form.method, trx: "" }); reqs.reload();
  }, "Request sent");
  const record = (a: Ag) => run(async () => {
    await rpc("admin_stock_sale", { p_agent: a.agent_id, p_coins: amount(form.coins, "Coins"), p_bdt: Number(form.bdt), p_method: form.method, p_trx: form.trx, p_note: "" });
    setSale(""); setForm({ coins: "", bdt: "", method: "bKash", trx: "" }); reload();
  }, "Stock added");

  const fields = (
    <div className="grid g4">
      <div className="inp"><input inputMode="numeric" placeholder="Coins" value={form.coins} onChange={(e) => setForm({ ...form, coins: e.target.value })} /></div>
      <div className="inp"><input inputMode="numeric" placeholder="Paid ৳" value={form.bdt} onChange={(e) => setForm({ ...form, bdt: e.target.value })} /></div>
      <div className="inp"><select value={form.method} onChange={(e) => setForm({ ...form, method: e.target.value })}>{["bKash", "Bank", "Card", "Cash"].map((m) => <option key={m}>{m}</option>)}</select></div>
      <div className="inp"><input placeholder="Transaction ID" value={form.trx} onChange={(e) => setForm({ ...form, trx: e.target.value })} /></div>
    </div>
  );
  const waiting = (reqs.data ?? []).filter((r) => r.status === "pending").length;

  return (
    <div>
      {agent && (
        <div className="card" style={{ marginBottom: 14 }}>
          <h3>Ask for coin stock</h3>
          {fields}
          <button type="button" className="btn gold" style={{ width: "100%", height: 46, marginTop: 16 }} onClick={submit}>Send request</button>
        </div>
      )}
      <div className="card">
        <h3>Agents buying coin stock <small>{waiting} waiting</small></h3>
        {reqs.loading || reqs.err ? <Loading err={reqs.err} /> : !reqs.data?.length ? <div className="empty"><img src={A.coinstack} alt="" />No requests yet</div> : (
          <div className="tw"><table className="tbl">
            <thead><tr><th>Agent</th><th>Coins</th><th>Paid (৳)</th><th>Discount</th><th>Method</th><th>Action</th></tr></thead>
            <tbody>{reqs.data.map((r, i) => (
              <tr key={r.id} style={{ ["--i" as string]: i }}>
                <td><div className="who"><img src={face(r.agent ?? { id: r.agent_id })} alt="" /><div><b>{r.agent?.username}</b><small>Official Agent · {when(r.created_at)}</small></div></div></td>
                <td><b style={{ color: "var(--gold)" }}>{fmt(r.coins)}</b></td>
                <td>{taka(r.bdt)}</td>
                <td><span className="chip ok">{discount(r.coins, r.bdt)}%</span></td>
                <td>{r.method} · {r.trx_id}</td>
                <td>{r.status !== "pending" ? <span className={"chip " + (r.status === "approved" ? "ok" : "bad")}>{r.status}</span>
                  : k === "superadmin" ? <div className="acts"><button type="button" className="btn green" onClick={() => decide(r, true)}>Approve</button><button type="button" className="btn ghost" onClick={() => decide(r, false)}>Reject</button></div>
                  : agent ? <span className="chip wait">waiting</span> : <LockTag>Super Admin approves</LockTag>}</td>
              </tr>
            ))}</tbody>
          </table></div>
        )}
        <small className="muted">Agents get 10–15% off by pack size instead of commission. Users buy only from agents marked Official.</small>
      </div>
      {agents.loading ? <Loading err={agents.err} /> : (
        <div className="g3">{(agents.data ?? []).filter((a) => !agent || a.agent_id === me.id).map((a, i) => (
          <div key={a.agent_id} className="card kpi tilt" style={{ ["--i" as string]: i }}>
            <img src={A.chest} alt="" /><small>AGENT STOCK</small><b>{short(a.coins)}</b>
            <div style={{ fontWeight: 700 }}>{a.display_name || a.username}</div>
            <span className="d up">{short(a.coins_today)} sold today · {a.waiting} orders waiting</span>
            {k === "superadmin" && <button type="button" className="btn ghost" style={{ marginTop: 10, width: "100%" }} onClick={() => setSale(sale === a.agent_id ? "" : a.agent_id)}>{sale === a.agent_id ? "Close" : "Record a sale"}</button>}
          </div>
        ))}</div>
      )}
      {sale && agents.data && (
        <div className="card" style={{ marginTop: 14 }}>
          <h3>Stock sold to {agents.data.find((a) => a.agent_id === sale)?.username}</h3>
          {fields}
          <button type="button" className="btn gold" style={{ width: "100%", height: 46, marginTop: 16 }} onClick={() => record(agents.data!.find((a) => a.agent_id === sale)!)}>Add stock</button>
        </div>
      )}
    </div>
  );
}

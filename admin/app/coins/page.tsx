"use client";
// Send coins with a note. Super Admin creates coins, Admin sends from their own wallet, agents from their store.
import { useState } from "react";
import { amount, fmt, rpc, supabase, when } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A } from "@/lib/art";
import { short, useAsk } from "@/components/kit";
import { useAsync } from "@/components/ui";

const REASONS = ["Event reward", "Weekend Gala prize", "Compensation for a bug", "Agent stock correction"];
type T = { id: number; coins: number; note: string | null; created_at: string; to: { username: string } | null };

export default function SendCoins() {
  const me = useMe()!;
  const run = useRun();
  const ask = useAsk();
  const k = roleKey(me);
  const [to, setTo] = useState("");
  const [coins, setCoins] = useState("");
  const [why, setWhy] = useState("");

  const info = useAsync(async () => {
    const month = new Date(); month.setDate(1); month.setHours(0, 0, 0, 0);
    const [recent, used, cap, stock] = await Promise.all([
      supabase.from("coin_transfers").select("id, coins, note, created_at, to:profiles!coin_transfers_to_id_fkey(username)").eq("from_id", me.id).order("id", { ascending: false }).limit(6),
      supabase.from("coin_transfers").select("coins").eq("from_id", me.id).eq("kind", "user").gte("created_at", month.toISOString()),
      supabase.from("app_settings").select("value").eq("key", "staff_transfer_monthly_max_coins").maybeSingle(),
      k === "agent" ? supabase.from("agent_stock").select("coins").eq("agent_id", me.id).maybeSingle() : Promise.resolve({ data: null }),
    ]);
    return {
      recent: (recent.data ?? []) as unknown as T[],
      used: (used.data ?? []).reduce((a, x) => a + Number(x.coins), 0),
      cap: Number(cap.data?.value ?? 100000000),
      stock: Number(stock.data?.coins ?? 0),
    };
  });
  const v = info.data;

  const send = () => run(async () => {
    const c = amount(coins, "Coins");
    if (!c) throw new Error("Add an amount");
    if (k !== "agent" && !why) throw new Error("Pick a reason. Every transfer needs a note.");
    const u = await rpc<{ id: string; username: string } | null>("find_user", { p_public: Number(to) });
    if (!u) throw new Error("No user with that ID");
    ask(`Send ${fmt(c)} coins?`, `To ${u.username} (ID ${to}).`, "coin", () => run(async () => {
      if (k === "superadmin") await rpc("admin_grant", { p_user: u.id, p_coins: c, p_diamonds: 0, p_reason: why });
      else if (k === "agent") await rpc("store_transfer", { p_to_public: Number(to), p_coins: c, p_diamonds: 0, p_note: why });
      else await rpc("user_transfer", { p_to_public: Number(to), p_coins: c, p_diamonds: 0, p_note: why });
      setTo(""); setCoins(""); info.reload();
    }, `${fmt(c)} coins sent to ${u.username}`));
  });

  return (
    <div className="g2e" style={{ marginTop: 0 }}>
      <div className="card">
        <h3>Send coins with a note</h3>
        <label className="l">User ID</label><div className="inp"><input inputMode="numeric" placeholder="e.g. 100245" value={to} onChange={(e) => setTo(e.target.value)} /></div>
        <label className="l">Amount</label><div className="inp"><input inputMode="numeric" placeholder="e.g. 5000000" value={coins} onChange={(e) => setCoins(e.target.value)} /></div>
        <label className="l">Reason{k !== "agent" && " (required)"}</label>
        <div className="inp"><select value={why} onChange={(e) => setWhy(e.target.value)}><option value="">Pick a reason…</option>{(k === "agent" ? ["Coin sale"] : REASONS).map((r) => <option key={r}>{r}</option>)}</select></div>
        <button type="button" className="btn gold" style={{ width: "100%", height: 46, marginTop: 16 }} onClick={send}>Send coins</button>
      </div>
      <div className="card">
        {k === "superadmin" ? (
          <><h3>Your monthly limit</h3><b style={{ font: "700 26px Cinzel" }}>No limit</b><div style={{ color: "var(--mute)", fontSize: 13, marginTop: 6 }}>Super Admin. Every transfer is still saved in the audit log.</div></>
        ) : k === "agent" ? (
          <><h3>Your coin store</h3><b style={{ font: "700 26px Cinzel" }}>{short(v?.stock)}</b> <span style={{ color: "var(--mute)" }}>coins ready to sell</span></>
        ) : (
          <><h3>Your monthly limit</h3><b style={{ font: "700 26px Cinzel" }}>{short(v?.used)}</b> <span style={{ color: "var(--mute)" }}>of {short(v?.cap)} used</span>
            <div className="meter"><i style={{ width: `${Math.min(100, ((v?.used ?? 0) / (v?.cap || 1)) * 100)}%` }} /></div>
            <div style={{ color: "var(--mute)", fontSize: 13, marginTop: 10 }}>Admins send only from their own wallet, always with a reason. Resets on the 1st.</div></>
        )}
        <div className="list" style={{ marginTop: 14 }}>{(v?.recent ?? []).map((t) => (
          <div key={t.id}><img src={A.coin} alt="" /><div className="t"><b>{fmt(t.coins)} → {t.to?.username}</b><small>{t.note || "No note"} · {when(t.created_at)}</small></div></div>
        ))}</div>
      </div>
    </div>
  );
}

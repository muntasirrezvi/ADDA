"use client";
import { useState } from "react";
import { fmt, rpc, when } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Empty, Field, Loading, Page, useAsync } from "@/components/ui";

type Row = { id: number; tier: string; price: number; currency: "coins" | "diamonds"; active: boolean; sold_at: string | null; forever: boolean; expires_at: string | null;
  owner: { id: string; username: string; public_id: number } | null };

const TIERS: [string, string][] = [["legend", "Legend (1–2 digits)"], ["triple", "3 same digits"], ["quad", "4 same digits"], ["six", "6 same digits"], ["seven", "7 same digits"], ["special", "Special"]];

export default function UniqueIds() {
  const run = useRun();
  const [tab, setTab] = useState<"sale" | "sold" | "hidden">("sale");
  const list = useAsync(() => rpc<Row[]>("admin_fancy_list"));
  const [edit, setEdit] = useState<Record<number, Partial<Row>>>({});
  const [nw, setNw] = useState({ id: "", tier: "special", price: "", currency: "coins" });
  const val = <K extends keyof Row>(r: Row, k: K) => (edit[r.id]?.[k] ?? r[k]) as Row[K];
  const set = (id: number, k: keyof Row, v: unknown) => setEdit((e) => ({ ...e, [id]: { ...e[id], [k]: v } }));
  const owned = (r: Row) => !!r.owner;
  const rows = (list.data ?? []).filter((r) => (tab === "sold" ? owned(r) : tab === "hidden" ? !owned(r) && !r.active : !owned(r) && r.active));
  const income = (list.data ?? []).filter((r) => r.forever && r.owner && r.currency === "coins").reduce((s, r) => s + Number(r.price), 0);

  const save = (r: Row) => run(async () => {
    await rpc("admin_fancy_save", { p_id: r.id, p_tier: val(r, "tier"), p_price: Number(val(r, "price")), p_currency: val(r, "currency"), p_active: val(r, "active") });
    setEdit((e) => { const n = { ...e }; delete n[r.id]; return n; });
    list.reload();
  }, "Saved");

  return (
    <Page title="Unique IDs" sub="Short, special numbers people buy once and keep forever. Each number is sold only one time — after it is bought nobody else can get it. 500,000 coins ≈ $1.">
      <div className="grid g2 mb">
        <div className="card form">
          <h3 style={{ margin: 0 }}>Add a number</h3>
          <div className="row">
            <Field label="ID"><input type="number" value={nw.id} onChange={(e) => setNw({ ...nw, id: e.target.value })} placeholder="e.g. 5555" style={{ width: 130 }} /></Field>
            <Field label="Group"><select value={nw.tier} onChange={(e) => setNw({ ...nw, tier: e.target.value })}>{TIERS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></Field>
          </div>
          <div className="row">
            <Field label="Price" hint={nw.price ? fmt(nw.price) : undefined}><input type="number" value={nw.price} onChange={(e) => setNw({ ...nw, price: e.target.value })} style={{ width: 160 }} /></Field>
            <Field label="Paid with"><select value={nw.currency} onChange={(e) => setNw({ ...nw, currency: e.target.value })}><option value="coins">Coins</option><option value="diamonds">💎 Diamonds</option></select></Field>
          </div>
          <div className="row end">
            <button className="gold sm" onClick={() => run(async () => {
              await rpc("admin_fancy_save", { p_id: Number(nw.id), p_tier: nw.tier, p_price: Number(nw.price), p_currency: nw.currency, p_active: true });
              setNw({ ...nw, id: "", price: "" });
              list.reload();
            }, "Added to the shop")}>Add</button>
          </div>
        </div>
        <div className="card">
          <h3 style={{ marginTop: 0 }}>Price guide</h3>
          <p className="muted sm" style={{ marginTop: 0 }}>Starting prices: 1-digit 300M · 2-digit & 100: 150M · 111–999: 100M · 1111–9999: 50M · 3-digit special: 60M · 111111–999999 & 123456: 30M · 4-digit special: 25M · 7 same digits: 20M.</p>
          <p className="sm" style={{ marginBottom: 0 }}>Sold so far: <b>{(list.data ?? []).filter((r) => r.forever && r.owner).length}</b> IDs · <b>{fmt(income)}</b> coins</p>
        </div>
      </div>
      <div className="tabs">{(["sale", "sold", "hidden"] as const).map((t) => <button key={t} className={"sm" + (t === tab ? " on" : "")} onClick={() => setTab(t)}>{t === "sale" ? "For sale" : t === "sold" ? "Sold / in use" : "Hidden"}</button>)}</div>
      {list.loading || list.err ? <Loading err={list.err} /> : !rows.length ? <Empty>Nothing here</Empty> : (
        <div className="card tw">
          <table>
            <thead><tr><th>ID</th><th>Group</th><th>Price</th><th>Paid with</th>{tab === "sold" ? <><th>Owner</th><th>Bought</th></> : <><th>On sale</th><th /></>}</tr></thead>
            <tbody>{rows.map((r) => (
              <tr key={r.id}>
                <td><b>{r.id}</b></td>
                <td>{tab === "sold" ? <span className="sm">{r.tier}</span> : <select value={val(r, "tier")} onChange={(e) => set(r.id, "tier", e.target.value)}>{TIERS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select>}</td>
                <td>{tab === "sold" ? fmt(r.price) : <><input type="number" value={val(r, "price")} onChange={(e) => set(r.id, "price", e.target.value)} style={{ width: 130 }} /><div className="muted sm">{fmt(val(r, "price"))}</div></>}</td>
                <td>{tab === "sold" ? r.currency : <select value={val(r, "currency")} onChange={(e) => set(r.id, "currency", e.target.value)}><option value="coins">Coins</option><option value="diamonds">💎 Diamonds</option></select>}</td>
                {tab === "sold" ? (
                  <>
                    <td>{r.owner?.username} <span className="muted sm">({r.owner?.public_id})</span> {!r.forever && <Badge tone="dim">old 30-day rental</Badge>}</td>
                    <td className="sm">{r.forever ? when(r.sold_at) : `ends ${when(r.expires_at)}`}</td>
                  </>
                ) : (
                  <>
                    <td><input type="checkbox" checked={val(r, "active")} onChange={(e) => set(r.id, "active", e.target.checked)} /></td>
                    <td className="act">
                      <div className="row end">
                        {edit[r.id] && <button className="gold sm" onClick={() => save(r)}>Save</button>}
                        <button className="ghost sm danger" onClick={() => confirm(`Remove ID ${r.id} from the shop?`) && run(async () => { await rpc("admin_fancy_remove", { p_id: r.id }); list.reload(); }, "Removed")}>Remove</button>
                      </div>
                    </td>
                  </>
                )}
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

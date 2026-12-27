"use client";
// Gift and store prices in one table, like the approved console.
import { useState } from "react";
import { fmt, supabase } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { A } from "@/lib/art";
import { Loading, useAsync } from "@/components/ui";

const RAW = "https://raw.githubusercontent.com/muntasirrezvi/ADDA/main/app/assets/";
type Item = { key: string; table: "gifts" | "store_items"; id: string; name: string; type: string; price: number; col: "price" | "price_7"; active: boolean; art: string; unit: string };

export default function Store() {
  const run = useRun();
  const [edit, setEdit] = useState<Record<string, { price?: string; active?: boolean }>>({});
  const list = useAsync(async () => {
    const [g, s] = await Promise.all([
      supabase.from("gifts").select("id, name, price, active, icon_url, category, sort").is("removed_at", null).order("sort"),
      supabase.from("store_items").select("id, name, kind, price_7, active, currency, sort").order("kind").order("sort"),
    ]);
    if (g.error) throw g.error;
    if (s.error) throw s.error;
    return [
      ...g.data.map((x): Item => ({ key: "g" + x.id, table: "gifts", id: x.id, name: x.name, type: x.category === "gift" ? "Gift" : `Gift · ${x.category}`, price: x.price, col: "price", active: x.active, art: x.icon_url || `${RAW}gifts/${x.id}.webp`, unit: "coins" })),
      ...s.data.map((x): Item => ({ key: "s" + x.id, table: "store_items", id: x.id, name: x.name, type: `${x.kind[0].toUpperCase()}${x.kind.slice(1)} · 7 days`, price: x.price_7, col: "price_7", active: x.active, art: `${RAW}store/${x.id}.webp`, unit: x.currency })),
    ];
  });
  const items = list.data ?? [];
  const dirty = Object.keys(edit).length;

  const save = () => run(async () => {
    for (const it of items) {
      const c = edit[it.key];
      if (!c) continue;
      const patch: Record<string, unknown> = {};
      if (c.price !== undefined) {
        const n = Number(c.price);
        if (!Number.isInteger(n) || n <= 0) throw new Error(`${it.name}: price must be a whole number above 0`);
        patch[it.col] = n;
      }
      if (c.active !== undefined) patch.active = c.active;
      const { data, error } = await supabase.from(it.table).update(patch).eq("id", it.id).select("id");
      if (error) throw error;
      if (!data?.length) throw new Error(`${it.name} could not be saved`);
    }
    setEdit({}); list.reload();
  }, "Prices saved. Users see the new prices right away.");

  return (
    <div className="card">
      <h3>Gifts and store prices <small>1,000,000 coins = $1 · about ৳122</small></h3>
      {list.loading || list.err ? <Loading err={list.err} /> : (
        <div className="tw"><table className="tbl">
          <thead><tr><th>Item</th><th>Type</th><th>Price (coins)</th><th>On sale</th></tr></thead>
          <tbody>{items.map((it, i) => {
            const on = edit[it.key]?.active ?? it.active;
            return (
              <tr key={it.key} style={{ ["--i" as string]: Math.min(i, 12) }}>
                <td><div className="who"><img src={it.art} alt="" loading="lazy" style={{ borderRadius: 10, border: 0, objectFit: "contain" }} onError={(e) => { e.currentTarget.onerror = null; e.currentTarget.src = A.giftbox; }} /><b>{it.name}</b></div></td>
                <td style={{ color: "var(--mute)" }}>{it.type}{it.unit === "diamonds" ? " · diamonds" : ""}</td>
                <td><div className="inp" style={{ height: 36, maxWidth: 150 }}><input inputMode="numeric" value={edit[it.key]?.price ?? String(it.price)} title={fmt(it.price)} onChange={(e) => setEdit({ ...edit, [it.key]: { ...edit[it.key], price: e.target.value } })} /></div></td>
                <td><button type="button" className={"sw" + (on ? " on" : "")} aria-label={"On sale: " + it.name} aria-pressed={on} onClick={() => setEdit({ ...edit, [it.key]: { ...edit[it.key], active: !on } })} /></td>
              </tr>
            );
          })}</tbody>
        </table></div>
      )}
      <button type="button" className="btn gold" style={{ marginTop: 8 }} disabled={!dirty} onClick={save}>Save changes</button>
    </div>
  );
}

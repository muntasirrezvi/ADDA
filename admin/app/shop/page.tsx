"use client";
import { useState } from "react";
import { supabase, fmt } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Loading, Page, useAsync } from "@/components/ui";

type Item = { id: string; kind: "frame" | "crown" | "entrance"; currency: "coins" | "diamonds"; name: string; price_7: number; price_30: number; min_vip: number; sort: number; active: boolean };

const ART = "https://raw.githubusercontent.com/muntasirrezvi/ADDA/main/app/assets/store/";

export default function Shop() {
  const run = useRun();
  const list = useAsync(async () => {
    const { data, error } = await supabase.from("store_items").select("*").order("kind").order("sort");
    if (error) throw error;
    return data as Item[];
  });
  const [edit, setEdit] = useState<Record<string, Partial<Item>>>({});
  const val = (it: Item, k: keyof Item) => (edit[it.id]?.[k] ?? it[k]) as never;
  const set = (id: string, k: keyof Item, v: unknown) => setEdit((e) => ({ ...e, [id]: { ...e[id], [k]: v } }));

  const save = async (it: Item) => {
    const ch = edit[it.id];
    if (!ch) return;
    for (const k of ["price_7", "price_30", "min_vip", "sort"] as const) {
      if (ch[k] !== undefined && (!Number.isFinite(Number(ch[k])) || Number(ch[k]) < 0)) throw new Error(`${k} must be a number ≥ 0`);
    }
    const { error } = await supabase.from("store_items").update(ch).eq("id", it.id);
    if (error) throw error;
    setEdit((e) => { const n = { ...e }; delete n[it.id]; return n; });
    list.reload();
  };

  return (
    <Page title="Store — entrances, frames & crowns" sub="Prices people pay (in coins, or in diamonds for the premium collection) to use a room entrance, photo frame or crown for 7 or 30 days. Buying again adds days. VIP sets the lowest VIP level that can buy it. Room themes are on the Homepage page.">
      {list.loading ? <Loading err={list.err} /> : (
        <div className="card tw">
          <table>
            <thead><tr><th /><th>Name</th><th>Type</th><th>Paid with</th><th>7 days</th><th>30 days</th><th>VIP</th><th>Order</th><th>On sale</th><th /></tr></thead>
            <tbody>{(list.data ?? []).map((it) => (
              <tr key={it.id}>
                <td><img src={`${ART}${it.id}.webp`} alt="" width={44} height={44} style={{ objectFit: "contain" }} /></td>
                <td><input value={val(it, "name")} onChange={(e) => set(it.id, "name", e.target.value)} /></td>
                <td className="sm">{it.kind}</td>
                <td>
                  <select value={val(it, "currency")} onChange={(e) => set(it.id, "currency", e.target.value)}>
                    <option value="coins">Coins</option>
                    <option value="diamonds">💎 Diamonds</option>
                  </select>
                </td>
                <td><input type="number" value={val(it, "price_7")} onChange={(e) => set(it.id, "price_7", Number(e.target.value))} style={{ width: 110 }} /><div className="muted sm">{fmt(val(it, "price_7"))}</div></td>
                <td><input type="number" value={val(it, "price_30")} onChange={(e) => set(it.id, "price_30", Number(e.target.value))} style={{ width: 110 }} /><div className="muted sm">{fmt(val(it, "price_30"))}</div></td>
                <td><input type="number" value={val(it, "min_vip")} onChange={(e) => set(it.id, "min_vip", Number(e.target.value))} style={{ width: 56 }} /></td>
                <td><input type="number" value={val(it, "sort")} onChange={(e) => set(it.id, "sort", Number(e.target.value))} style={{ width: 56 }} /></td>
                <td><input type="checkbox" checked={val(it, "active")} onChange={(e) => set(it.id, "active", e.target.checked)} /></td>
                <td className="act">{edit[it.id] && <button className="gold sm" onClick={() => run(() => save(it), "Saved")}>Save</button>}</td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </Page>
  );
}

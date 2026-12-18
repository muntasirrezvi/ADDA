"use client";
import { useMemo, useState } from "react";
import { fmt, rpc, supabase } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { Badge, Field, Loading, Page, useAsync } from "@/components/ui";

type PoolItem = { gift: string; w: number };
type Box = { id: string; name: string; price: number; color: string; active: boolean; sort: number; pool: PoolItem[]; payback: number | null };
type Gift = { id: string; name: string; price: number };

const blank: Box = { id: "", name: "", price: 1000000, color: "gold", active: true, sort: 9, pool: [], payback: null };

export default function Mystery() {
  const boxes = useAsync(() => rpc<Box[]>("admin_mystery_list"));
  const gifts = useAsync(async () => {
    const { data, error } = await supabase.from("gifts").select("id, name, price").eq("category", "gift").eq("active", true).is("removed_at", null).order("price");
    if (error) throw error;
    return data as Gift[];
  });
  const [adding, setAdding] = useState(false);
  if (boxes.loading || gifts.loading || boxes.err || gifts.err) return <Page title="Mystery boxes"><Loading err={boxes.err || gifts.err} /></Page>;
  return (
    <Page title="Mystery boxes" sub="A gift box with a surprise inside. The sender pays the box price; one gift from the list comes out (chosen by chance) and goes to the receiver, who earns diamonds for that gift. People see every gift and its chance before they pay."
      actions={<button className="gold sm" onClick={() => setAdding(true)}>New box</button>}>
      <div className="grid g2">
        {adding && <BoxCard box={blank} gifts={gifts.data ?? []} isNew onSaved={() => { setAdding(false); boxes.reload(); }} />}
        {(boxes.data ?? []).map((b) => <BoxCard key={b.id} box={b} gifts={gifts.data ?? []} onSaved={boxes.reload} />)}
      </div>
    </Page>
  );
}

function BoxCard({ box, gifts, isNew, onSaved }: { box: Box; gifts: Gift[]; isNew?: boolean; onSaved: () => void }) {
  const run = useRun();
  const [b, setB] = useState<Box>(box);
  const [add, setAdd] = useState("");
  const price = (id: string) => gifts.find((g) => g.id === id)?.price ?? 0;
  const total = b.pool.reduce((s, p) => s + Number(p.w || 0), 0);
  const payback = useMemo(() => (total > 0 && b.price > 0 ? b.pool.reduce((s, p) => s + Number(p.w || 0) * price(p.gift), 0) / total / b.price * 100 : 0),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [b, total]);
  const setW = (i: number, w: string) => setB({ ...b, pool: b.pool.map((p, j) => (j === i ? { ...p, w: Number(w) } : p)) });
  const tone = payback > 100 ? "red" : payback >= 80 ? "green" : "gold";
  return (
    <div className="card form">
      <div className="row" style={{ justifyContent: "space-between" }}>
        <h3 style={{ margin: 0 }}>{isNew ? "New box" : b.name}</h3>
        <Badge tone={tone}>Pays back {payback.toFixed(1)}%</Badge>
      </div>
      <div className="row">
        {isNew && <Field label="Box id"><input value={b.id} onChange={(e) => setB({ ...b, id: e.target.value })} placeholder="diamond_box" style={{ width: 140 }} /></Field>}
        <Field label="Name"><input value={b.name} onChange={(e) => setB({ ...b, name: e.target.value })} style={{ width: 150 }} /></Field>
        <Field label="Price (coins)" hint={fmt(b.price)}><input type="number" value={b.price} onChange={(e) => setB({ ...b, price: Number(e.target.value) })} style={{ width: 130 }} /></Field>
        <Field label="Look"><select value={b.color} onChange={(e) => setB({ ...b, color: e.target.value })}><option value="bronze">Bronze</option><option value="silver">Silver</option><option value="gold">Gold</option></select></Field>
        <Field label="Order"><input type="number" value={b.sort} onChange={(e) => setB({ ...b, sort: Number(e.target.value) })} style={{ width: 60 }} /></Field>
      </div>
      <div className="tw" style={{ border: "1px solid var(--line)", borderRadius: 10 }}>
        <table>
          <thead><tr><th>Gift inside</th><th>Worth</th><th>Weight</th><th>Chance</th><th /></tr></thead>
          <tbody>{b.pool.map((p, i) => (
            <tr key={p.gift}>
              <td>{gifts.find((g) => g.id === p.gift)?.name ?? p.gift}</td>
              <td className="sm" style={{ color: price(p.gift) > b.price ? "#6fd6b5" : undefined }}>{fmt(price(p.gift))}</td>
              <td><input type="number" value={p.w} onChange={(e) => setW(i, e.target.value)} style={{ width: 80 }} /></td>
              <td className="sm">{total > 0 ? ((Number(p.w || 0) / total) * 100).toFixed(2) : "0"}%</td>
              <td className="act"><button className="ghost sm danger" onClick={() => setB({ ...b, pool: b.pool.filter((_, j) => j !== i) })}>✕</button></td>
            </tr>
          ))}</tbody>
        </table>
      </div>
      <div className="row">
        <select value={add} onChange={(e) => setAdd(e.target.value)} style={{ flex: 1, minWidth: 0 }}>
          <option value="">Add a gift…</option>
          {gifts.filter((g) => !b.pool.some((p) => p.gift === g.id)).map((g) => <option key={g.id} value={g.id}>{g.name} · {fmt(g.price)}</option>)}
        </select>
        <button className="sm" disabled={!add} onClick={() => { setB({ ...b, pool: [...b.pool, { gift: add, w: 100 }] }); setAdd(""); }}>Add</button>
      </div>
      <small className="muted">Bigger weight = comes out more often. Keep &quot;pays back&quot; under 100% (about 85–95%) or the box gives away more than it takes. Green worth = bigger than the box price.</small>
      <div className="row" style={{ justifyContent: "space-between" }}>
        <label className="row sm"><input type="checkbox" checked={b.active} onChange={(e) => setB({ ...b, active: e.target.checked })} /> On sale</label>
        <button className="gold sm" onClick={() => run(async () => {
          await rpc("admin_mystery_save", { p_id: b.id, p_name: b.name, p_price: b.price, p_color: b.color, p_pool: b.pool, p_active: b.active, p_sort: b.sort });
          onSaved();
        }, "Box saved")}>Save</button>
      </div>
    </div>
  );
}

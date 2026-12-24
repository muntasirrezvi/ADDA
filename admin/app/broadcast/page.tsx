"use client";
import Link from "next/link";
import { useState } from "react";
import { rpc, supabase } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { A, type ArtKey } from "@/lib/art";
import { useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

const TO: [string, string][] = [["all", "Everyone"], ["bd", "Bangladesh"], ["me", "Middle East"], ["vip", "VIP users"], ["hosts", "Hosts only"]];
const ARTS: ArtKey[] = ["mic", "gems", "star", "megaphone"];

export default function Broadcast() {
  const run = useRun();
  const ask = useAsk();
  const [body, setBody] = useState("");
  const [to, setTo] = useState("all");
  const banners = useAsync(async () => {
    const { data, error } = await supabase.from("banners").select("id, title, image_url, active").is("removed_at", null).order("sort");
    if (error) throw error;
    return data;
  });
  const send = () => {
    if (!body.trim()) return run(async () => { throw new Error("Write a message first"); });
    ask("Send this message?", `To: ${TO.find((t) => t[0] === to)![1]}. It cannot be taken back.`, "megaphone", () => run(async () => {
      await rpc<number>("admin_broadcast_to", { p_title: "Adda", p_body: body, p_to: to }); setBody("");
    }, "Broadcast sent"));
  };
  const flip = (id: number, on: boolean) => run(async () => {
    const { data, error } = await supabase.from("banners").update({ active: on }).eq("id", id).select("id");
    if (error) throw error;
    if (!data?.length) throw new Error("Could not change the banner");
    banners.reload();
  }, on ? "Banner on" : "Banner off");

  return (
    <div className="g2e" style={{ marginTop: 0 }}>
      <div className="card">
        <h3>Send a broadcast</h3>
        <textarea className="ta" maxLength={160} placeholder="Weekend Gala starts at 10 PM 🎉" value={body} onChange={(e) => setBody(e.target.value)} />
        <label className="l">Send to</label>
        <div className="inp"><select value={to} onChange={(e) => setTo(e.target.value)}>{TO.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select></div>
        <button type="button" className="btn gold" style={{ width: "100%", height: 46, marginTop: 16 }} onClick={send}>Send now</button>
      </div>
      <div className="card">
        <h3>Home banners</h3>
        {banners.loading || banners.err ? <Loading err={banners.err} /> : (
          <div className="list">
            {banners.data?.map((b, i) => (
              <div key={b.id}>
                <img src={b.image_url || A[ARTS[i % ARTS.length]]} alt="" />
                <div className="t"><b>{b.title}</b><small>Home carousel</small></div>
                <button type="button" className={"sw" + (b.active ? " on" : "")} aria-label="Banner on" aria-pressed={b.active} onClick={() => flip(b.id, !b.active)} />
              </div>
            ))}
            {!banners.data?.length && <div className="muted">No banners yet</div>}
          </div>
        )}
        <Link href="/homepage/" className="btn ghost" style={{ marginTop: 10, textDecoration: "none" }}>+ Add banner</Link>
      </div>
    </div>
  );
}

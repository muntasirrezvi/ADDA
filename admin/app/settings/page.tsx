"use client";
import { rpc, supabase } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { roleKey } from "@/components/roles";
import { A, type ArtKey } from "@/lib/art";
import { LockTag, useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";
import type { ReactNode } from "react";

const truthy = (v: unknown, d: boolean) => (v === undefined || v === null ? d : v === true || v === "true" || v === 1);

export default function Settings() {
  const me = useMe()!;
  const run = useRun();
  const ask = useAsk();
  const owner = roleKey(me) === "superadmin";
  const data = useAsync(async () => {
    const [s, g, v] = await Promise.all([
      supabase.from("app_settings").select("key, value"),
      supabase.from("gifts").select("active").eq("id", "mystery").maybeSingle(),
      supabase.functions.invoke("agora-token", { body: { kind: "status" } }),
    ]);
    if (s.error) throw s.error;
    return { s: Object.fromEntries(s.data.map((r) => [r.key, r.value])) as Record<string, unknown>, mystery: g.data?.active as boolean | undefined, livekit: v.data?.livekit === true };
  });
  if (data.loading || data.err || !data.data) return <Loading err={data.err} />;
  const { s, mystery, livekit } = data.data;
  const voice = s.voice_provider === "livekit" ? "livekit" : "agora";
  const setVoice = (v: string) => ask(`Switch voice to ${v === "livekit" ? "LiveKit" : "Agora"}?`, "People in rooms and calls move over within about 30 seconds, with a short gap in sound.", "warn", () => run(async () => { await rpc("admin_set_setting", { p_key: "voice_provider", p_value: v }); data.reload(); }, "Voice server changed"));
  const set = (key: string, value: boolean, label: string) => run(async () => { await rpc("admin_set_setting", { p_key: key, p_value: value }); data.reload(); }, `${value ? "On" : "Off"}: ${label}`);
  const sw = (label: string, on: boolean, change: (v: boolean) => void) => <button type="button" className={"sw" + (on ? " on" : "")} aria-label={label} aria-pressed={on} onClick={() => change(!on)} />;
  const maint = truthy(s.maintenance, false);
  const salary = truthy(s.host_salary_enabled, false);

  const rows: [ArtKey, string, string, ReactNode][] = [
    ["tools", "Maintenance mode", "Users see a back-soon screen", sw("Maintenance mode", maint, (v) => v
      ? ask("Turn maintenance on?", "Everyone sees a back-soon screen until you turn it off.", "warn", () => set("maintenance", true, "Maintenance mode"))
      : set("maintenance", false, "Maintenance mode"))],
    ["controller", "Games", "Coins only, just for fun", sw("Games", truthy(s.games_enabled, true), (v) => set("games_enabled", v, "Games"))],
    ["mystery", "Mystery gift", "Shown in the gift box", mystery === undefined ? <LockTag>No such gift</LockTag> : sw("Mystery gift", mystery, (v) => run(async () => {
      const { data: d, error } = await supabase.from("gifts").update({ active: v }).eq("id", "mystery").select("id");
      if (error) throw error;
      if (!d?.length) throw new Error("Could not change it");
      data.reload();
    }, `${v ? "On" : "Off"}: Mystery gift`))],
    ["shield18", "Sign-up checks", "Terms and 18+ boxes", <LockTag key="l">Always on</LockTag>],
    ["key", "Salary systems", "Host salary, kept in the app", owner ? sw("Salary systems", salary, (v) => set("host_salary_enabled", v, "Host salary")) : <LockTag key="l">Super Admin only</LockTag>],
    ["vipmic", "Voice server", !livekit ? "Agora now · LiveKit is not set up yet" : voice === "livekit" ? "LiveKit now · no voice changer or room music" : "Agora now · LiveKit is ready",
      !owner ? <LockTag key="l">Super Admin only</LockTag> : <select key="v" aria-label="Voice server" value={voice} onChange={(e) => setVoice(e.target.value)}>
        <option value="agora">Agora</option>
        <option value="livekit" disabled={!livekit}>LiveKit</option>
      </select>],
  ];

  return (
    <div className="card">
      <h3>App and games</h3>
      {rows.map(([art, t, sub, ctl]) => (
        <div key={t} className="set"><img src={A[art]} alt="" /><div className="t"><b>{t}</b><small>{sub}</small></div>{ctl}</div>
      ))}
    </div>
  );
}

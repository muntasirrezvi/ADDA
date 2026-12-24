"use client";
import { rpc, supabase } from "@/lib/supabase";
import { useRun } from "@/components/Shell";
import { A, type ArtKey } from "@/lib/art";
import { useAsk } from "@/components/kit";
import { Loading, useAsync } from "@/components/ui";

const F: [string, ArtKey, string, string, string?][] = [
  ["voice_changer", "vipmic", "Voice changer", "Adda Plus: 6 fun voices on the mic"],
  ["translate", "megaphone", "Auto translate", "Adda Plus: read messages in your language"],
  ["hidden_visits", "eye", "Hidden visits", "Adda Plus: look at profiles without showing your name"],
  ["big_room", "group", "21 seats", "Adda Plus: rooms with host + 20 mics"],
  ["private_plus", "lock", "Private room for Plus only", "On: only Plus members can set a room password"],
  ["support_tickets", "headset", "Support messages", "Users write to the team inside the app"],
  ["gala", "trophycup", "Weekend Gala", "Fri 00:00 to Sat 22:00. Top 3 gifters and top 3 hosts get their prizes by themselves"],
  ["online_cards", "controller", "Rang Cards with friends", "Online table inside voice rooms (29 and Hazari come later)"],
  ["login_google", "key", "Google login", "Turn on only after the Google keys are set in Supabase", "Needs Google keys"],
  ["login_facebook", "key", "Facebook login", "Turn on only after the Facebook keys are set in Supabase", "Needs Facebook keys"],
];
const on = (v: unknown) => v === true || v === "true" || v === 1;

export default function Features() {
  const run = useRun();
  const ask = useAsk();
  const data = useAsync(async () => {
    const { data: rows, error } = await supabase.from("app_settings").select("key, value").like("key", "feature_%");
    if (error) throw error;
    return Object.fromEntries(rows.map((r) => [r.key, r.value])) as Record<string, unknown>;
  });
  if (data.loading || data.err || !data.data) return <Loading err={data.err} />;
  const s = data.data;
  const set = (key: string, value: boolean, label: string) => run(async () => { await rpc("admin_set_setting", { p_key: `feature_${key}`, p_value: value }); data.reload(); }, `${value ? "On" : "Off"}: ${label}`);

  return (
    <div className="card">
      <h3>Features</h3>
      <p className="mute">Off means users do not see it at all. Turn on when you need it.</p>
      {F.map(([key, art, title, sub, needs]) => {
        const v = on(s[`feature_${key}`]);
        const flip = () => !v && needs
          ? ask(`Turn on ${title}?`, `${needs}, and add adda://login to the redirect URLs there. Without them the button in the app will not work.`, "warn", () => set(key, true, title))
          : set(key, !v, title);
        return (
          <div key={key} className="set">
            <img src={A[art]} alt="" />
            <div className="t"><b>{title}</b><small>{sub}</small></div>
            <button type="button" className={"sw" + (v ? " on" : "")} aria-label={title} aria-pressed={v} onClick={flip} />
          </div>
        );
      })}
    </div>
  );
}

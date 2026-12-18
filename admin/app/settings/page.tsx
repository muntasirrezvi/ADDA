"use client";
import { useState } from "react";
import { rpc, supabase } from "@/lib/supabase";
import { useMe, useRun } from "@/components/Shell";
import { Field, Loading, Page, Toggle, useAsync } from "@/components/ui";

const KNOWN: [string, string, string][] = [
  ["pay_agent_enabled", "Agent top-ups (bKash, Nagad, Rocket)", "true or false"],
  ["luxcar_enabled", "Luxury Car game on", "true or false. false closes betting in Luxury Car for everyone."],
  ["luxcar_min_bet", "Luxury Car: minimum bet (coins)", "Default 1000."],
  ["luxcar_chips", "Luxury Car: chip amounts", "JSON list, e.g. [1000, 10000, 100000, 1000000, 5000000, 10000000, 50000000]. The app shows these coins."],
  ["pay_sslcommerz_enabled", "SSLCommerz card/bKash checkout", "true once your SSLCommerz merchant account is live"],
  ["pay_play_enabled", "Google Play in-app purchase", "true once products exist in Play Console"],
  ["topup_order_minutes", "Minutes a user has to pay an agent", ""],
  ["privacy_url", "Privacy policy link", 'JSON text, e.g. "https://adda.app/privacy"'],
  ["terms_url", "Terms of service link", 'JSON text, e.g. "https://adda.app/terms"'],
  ["coins_per_usd", "Coins per US dollar", "Shown prices and agent sales use this. Default 500000."],
  ["usd_to_bdt", "Taka per dollar", "Used when you set BDT prices for packs."],
  ["welcome_bonus", "Welcome bonus (coins)", "Given to every new account."],
  ["diamond_rate", "Diamonds per coin gifted", "Hosts receive this many diamonds per coin. Keep diamond_rate × diamond_to_coins below 1."],
  ["diamond_to_coins", "Coins per diamond (exchange)", ""],
  ["diamonds_per_usd", "Diamonds per $1 payout", ""],
  ["min_payout_diamonds", "Minimum withdrawal (diamonds)", "625000 diamonds = $1 by default."],
  ["withdraw_enabled", "Withdrawals open", "true or false. false hides the button for everyone."],
  ["withdraw_require_verified", "Withdraw: ID check required", "true = people must pass identity verification first."],
  ["withdraw_require_phone", "Withdraw: phone number required", "true = people must sign in with a verified phone number."],
  ["withdraw_min_account_days", "Withdraw: minimum account age (days)", "Blocks brand-new accounts from cashing out."],
  ["withdraw_cooldown_hours", "Withdraw: hours between requests", "0 = no waiting time."],
  ["withdraw_daily_max_diamonds", "Withdraw: daily maximum (diamonds)", ""],
  ["withdraw_fee_pct", "Withdraw: fee (%)", "Taken from the payout, e.g. 5 = 5%."],
  ["withdraw_methods", "Withdraw: payment methods", 'JSON list from "bkash","nagad","rocket","bank","payoneer"'],
  ["coins_per_diamond", "Exchange: coins for 1 diamond", "Default 2500000. Also sets the price of custom diamond purchases."],
  ["coin_exchange_enabled", "Exchange: coins → diamonds on", "true or false"],
  ["diamond_to_coins", "Exchange: coins for 1 diamond when selling diamonds", "Diamonds → coins rate. 0.3 = people get 30% of their diamonds back as coins."],
  ["transfer_enabled", "Transfers between users on", "true or false"],
  ["transfer_diamonds_enabled", "Users can send diamonds", "true or false"],
  ["transfer_min_coins", "Transfer: minimum coins", ""],
  ["transfer_daily_max_coins", "Transfer: daily max coins per person", ""],
  ["staff_transfer_monthly_max_coins", "Staff sending: monthly max coins (admin, manager, BD, moderator)", "Staff (not agents, not the owner) must write the event or reward in the note. 500,000 coins ≈ ৳122."],
  ["transfer_daily_max_diamonds", "Transfer: daily max diamonds per person", ""],
  ["transfer_fee_pct", "Transfer: fee on coins (%)", "0 = free"],
  ["custom_topup_enabled", "Custom amount purchases on", "true or false. Price uses the per-coin rate of the biggest package that fits."],
  ["custom_diamonds_enabled", "Users can buy diamonds", "true or false. Agents need diamond stock (Coin agents page)."],
  ["custom_min_coins", "Custom amount: minimum coins", ""],
  ["online_window_seconds", "Online status window (seconds)", "Someone shows Online if they were active within this time. Default 120."],
  ["checkin_base", "Daily reward: day 1 coins", "Default 10000."],
  ["checkin_growth", "Daily reward: daily increase", "0.2 = each day pays 20% more than the day before."],
  ["checkin_cycle", "Daily reward: days in a cycle", "After the last day it starts again at day 1. Default 7."],
  ["ai_avatar_enabled", "AI avatars on", "true or false. Needs CF_ACCOUNT_ID and CF_API_TOKEN secrets in Supabase."],
  ["ai_avatar_daily_limit", "AI avatars per person per day", "Cloudflare's free plan allows roughly a few hundred images a day in total."],
  ["creator_share", "Reel creator share", "0.8 = creator keeps 80% of donations."],
  ["min_bet", "Minimum game bet (coins)", ""],
  ["max_bet", "Maximum game bet (coins)", "0 = no maximum."],
  ["daily_game_loss_cap", "Daily game loss limit (coins)", "0 = no daily limit."],
  ["chest_reward_pct", "Game chests: reward share", "0.01 = a chest pays 1% of its betting milestone (5M chest pays 50K)."],
  ["game_rtp", "Games: pay-back rate", "0.95 = games pay back about 95% of bets over time."],
  ["vip_levels", "VIP levels: total coins bought", "JSON list, one number per level. [5000000, 15000000, …] = VIP 1 after 5M bought, VIP 2 after 15M …"],
  ["vip_days", "VIP premium days per purchase", "JSON list of [coins, days]. [[1000000,3],[5000000,5]] = a 1M purchase gives 3 days, 5M gives 5 days. +1 day per 2 VIP levels."],
  ["room_box_levels", "Room treasure boxes: room play needed", "JSON list of 5 numbers: coins played in a room today to open box 1…5."],
  ["room_box_pct", "Room treasure boxes: reward share", "JSON list of 5 numbers: 0.01 = a box pays about 1% of what that person played in the room today."],
  ["lucky_gift_table", "Lucky gifts: win table", "JSON list of [multiplier, chance]. [[10,0.01]] = 1% chance to win 10× what was spent."],
  ["event_bag_min", "Lucky Bag events: minimum coins", ""],
  ["referral_pct", "Referral commission", "0.10 = the inviter earns 10% of what their friends pay (in taka)."],
  ["referral_salary_enabled", "Referral commission on", "true = every purchase by an invited friend is recorded as commission to pay by hand. false = paused."],
  ["referral_monthly_pct", "Monthly bonus", "0.03 = inviters also get 3% of everything their friends bought in the whole month. Mark it paid on the Referrals page."],
  ["diamond_tasks", "Diamond tasks", "Diamonds each task pays: reel_share (+ reel_share_daily limit), reel_likes_100/500/1000, reel_views_10k, checkin_week, gifts_week (+ gifts_week_coins target), invite_buyer, room_week (+ room_week_coins target). Keep them small — diamonds are the premium currency."],
  ["rocket_levels", "Room Rocket levels (coins of fuel)", "List of gift totals that launch the rocket at each level, e.g. [3000000, 10000000, 30000000, 80000000, 200000000]. Resets every day."],
  ["rocket_reward_pct", "Room Rocket prize share", "Part of the level's fuel paid back as prizes when it launches. 0.08 = 8%. Top 3 get 40/25/15%, the rest share 20%."],
  ["banner_gift_min", "Flying banner: gift size", "A single gift worth at least this many coins flies across every phone with a Go button."],
  ["room_support_levels", "Room Support weekly levels", "Each level: weekly gift coins + unique visitors needed, and the coin reward for the owner and each partner (room admin)."],
  ["room_support_partner_max", "Room Support: partners paid per room", "How many room admins can claim the partner reward each week."],
  ["family_create_cost", "Family: cost to create", "Coins a user pays to create a family (club)."],
  ["family_levels", "Family levels", "Each level: total points (gift coins sent by members) needed and how many member seats the family gets."],
  ["lucky_jackpot_pct", "Lucky jackpot: share of lucky gifts", "Part of every lucky gift added to the worldwide jackpot. 0.01 = 1%."],
  ["lucky_jackpot_odds", "Lucky jackpot: odds", "1 in this many lucky gifts hits the jackpot (once the pool is above the minimum)."],
  ["lucky_jackpot_min", "Lucky jackpot: minimum pool", "The jackpot can only be won once the pool has at least this many coins."],
  ["daily_tasks", "Daily tasks", "List of tasks: key (checkin, join, chat, follow, gift, gift_big), title, need (how many) and points given."],
  ["wheel_cost", "Lucky wheel: points per spin", "Activity points needed for one spin."],
  ["wheel_prizes", "Lucky wheel prizes", "Each slice: coins or points, and w = how likely (bigger w = more often)."],
  ["event_banners", "Event center (home carousel)", "Cards on the home screen: title, sub, colors and action (wheel, tasks, family, vip, store, topup, rooms)."],
  ["referral_on_agent_sales", "Referral commission on agent sales", "false (recommended) = commission only on top-ups the company itself received. true = also pay commission when an agent sells coins to someone's invited friend (never to the agent who sold them)."],
  ["xp_rules", "ID level XP", "How much XP each activity gives: gift_coins_per_xp, received_diamonds_per_xp, bet_coins_per_xp (+ bet_daily_cap), buy_coins_per_xp, checkin, diamond_task, chat / join / mic / reel / follower (+ their _daily_cap). Lv L needs 50 × (L-1)² XP, up to Lv 100."],
  ["room_admin_max", "Room admins per room", "How many room admins one room can have at the same time."],
  ["device_reward_accounts", "Accounts per phone for free rewards", "Only this many accounts on one phone get the welcome bonus, daily check-in, diamond tasks, room boxes and lucky bags. Stops people making many accounts to farm coins."],
  ["diamond_exchange_enabled", "Diamonds → coins exchange", "true = people can change diamonds into coins (minimum 1,000 each time, rate = diamond_to_coins). false = diamonds can only be spent in the premium store."],
  ["diamond_exchange_daily_max", "Diamonds → coins: daily limit", "Most diamonds one person can change into coins per day (UTC). 0 = no limit."],
  ["finance_owner_bdt", "Owner OK above (taka)", "When a superintendent pays a referral commission or weekly salary of this many taka or more, it waits for the owner's approval in Payment approvals."],
  ["big_topup_bdt", "Big top-up alert (taka)", "The owner gets a notification when a top-up of this many taka or more is approved by someone else."],
  ["agent_bdt_per_million", "Agent price check (taka per 1M coins)", "Used by Money check: an agent who takes much less taka than this for the coins they sell is marked 'selling cheap'."],
  ["salary_levels", "Weekly salary levels", "List of {lv, payers, sales, bonus}: in a week (Sat–Fri) with at least `payers` paying friends and `sales` taka of their purchases, the inviter gets `bonus` taka on top of the commission."],
  ["coin_bdt_rate", "Taka per coin", "Used for referral commission when a purchase has no taka price (e.g. coins bought from an agent). 0.000244 = 500,000 coins for 122 taka (the app pack price)."],
  ["blocked_words", "Blocked chat words", 'JSON list, e.g. ["word1","word2"]. Matching words are masked with ***.'],
  ["support_contact", "Support contact", 'JSON text, e.g. "support@adda.app"'],
  ["maintenance", "Maintenance mode", "true shows a maintenance screen in the app."],
  ["maintenance_message", "Maintenance: message", 'JSON text shown on the maintenance screen.'],
  ["maintenance_until", "Maintenance: expected back", 'JSON text, e.g. "around 10 PM today". Empty "" hides it.'],
  ["login_google_enabled", "Google sign-in button", "true once Google is set up in Supabase → Authentication → Providers."],
  ["login_facebook_enabled", "Facebook sign-in button", "true once Facebook is set up in Supabase → Authentication → Providers."],
  ["min_app_version", "Minimum app version", 'Older apps are asked to update. JSON text, e.g. "1.0.0"'],
];

export default function Settings() {
  const run = useRun();
  const me = useMe();
  const [vals, setVals] = useState<Record<string, string>>({});
  const { loading, err, data } = useAsync(async () => {
    const { data, error } = await supabase.from("app_settings").select("key, value");
    if (error) throw error;
    const v: Record<string, string> = {};
    for (const r of data) v[r.key] = JSON.stringify(r.value);
    setVals(v);
    return v;
  });
  const save = (k: string) => run(async () => {
    let parsed: unknown;
    try { parsed = JSON.parse(vals[k]); } catch { throw new Error(`${k}: not valid JSON (text needs "quotes")`); }
    await rpc("admin_set_setting", { p_key: k, p_value: parsed });
  }, "Saved");
  if (loading || err || !data) return <Page title="Settings"><Loading err={err} /></Page>;
  const extra = Object.keys(vals).filter((k) => !KNOWN.some(([x]) => x === k) && k !== "home_layout");
  return (
    <Page title="Settings" sub={me?.role === "admin" ? "Changes apply to the app immediately." : "Only admins can change settings."}>
      <MaintenanceCard vals={vals} admin={me?.role === "admin"} onSaved={(k, v) => setVals((x) => ({ ...x, [k]: JSON.stringify(v) }))} />
      <div className="grid g2">
        {[...KNOWN, ...extra.map((k) => [k, k, ""] as [string, string, string])].map(([k, label, hint]) => (
          <div key={k} className="card">
            <Field label={label} hint={hint}>
              <div className="row"><input value={vals[k] ?? ""} onChange={(e) => setVals({ ...vals, [k]: e.target.value })} style={{ flex: 1 }} />
                <button className="sm" disabled={me?.role !== "admin"} onClick={() => save(k)}>Save</button></div>
            </Field>
          </div>
        ))}
      </div>
    </Page>
  );
}

/** Maintenance mode in one place: switch, message and expected return time. Staff (admin, superintendent, BD, moderator) can still use the app. */
function MaintenanceCard({ vals, admin, onSaved }: { vals: Record<string, string>; admin: boolean; onSaved: (k: string, v: unknown) => void }) {
  const run = useRun();
  const read = (k: string) => { try { return JSON.parse(vals[k] ?? "null"); } catch { return null; } };
  const on = read("maintenance") === true;
  const [msg, setMsg] = useState<string>(read("maintenance_message") ?? "");
  const [until, setUntil] = useState<string>(read("maintenance_until") ?? "");
  const put = (k: string, v: unknown) => run(async () => { await rpc("admin_set_setting", { p_key: k, p_value: v }); onSaved(k, v); }, k === "maintenance" ? (v ? "Maintenance ON — users see the maintenance screen" : "Maintenance OFF — app open again") : "Saved");
  return (
    <div className="card form mb" style={{ borderColor: on ? "#a8323e" : undefined }}>
      <div className="row" style={{ justifyContent: "space-between" }}>
        <div><h3 style={{ margin: 0 }}>🛠 Maintenance mode</h3><small className="muted">When on, everyone sees the maintenance screen. Staff (admin, superintendent, BD, moderator) can still sign in and test.</small></div>
        <Toggle on={on} onChange={(v) => admin && put("maintenance", v)} label={on ? "ON" : "OFF"} />
      </div>
      <div className="row" style={{ alignItems: "flex-end" }}>
        <div style={{ flex: 2, minWidth: 220 }}><Field label="Message"><input value={msg} onChange={(e) => setMsg(e.target.value)} placeholder="We are upgrading Adda…" /></Field></div>
        <div style={{ flex: 1, minWidth: 160 }}><Field label="Expected back"><input value={until} onChange={(e) => setUntil(e.target.value)} placeholder="around 10 PM today" /></Field></div>
        <button className="sm" disabled={!admin} onClick={() => { put("maintenance_message", msg); put("maintenance_until", until); }}>Save text</button>
      </div>
    </div>
  );
}

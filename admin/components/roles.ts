// Who may open what. The top three follow the approved console; BD, moderator and agent keep a smaller set.
import type { ArtKey } from "@/lib/art";

export type Role = "admin" | "superintendent" | "bd" | "moderator" | "agent";
export type RoleKey = "superadmin" | Role;
export type Me = { id: string; username: string; role: Role; is_owner?: boolean; avatar_url?: string | null; avatar_preset?: number | null };

export const roleKey = (me: { role: Role; is_owner?: boolean }): RoleKey => (me.role === "admin" && me.is_owner ? "superadmin" : me.role);

/** Names shown for each role. */
export const ROLE_LABEL: Record<string, string> = {
  superadmin: "Super Admin", owner: "Super Admin", admin: "Admin", superintendent: "Superintendent", bd: "BD", moderator: "Moderator", agent: "Agent", host: "Host", user: "User",
};

/** Roles this staff member may give to someone who now has [target] (same rules as the server). */
export function giveableRoles(me: { role: string; is_owner?: boolean } | null | undefined, target: string): string[] {
  if (!me) return [];
  if (me.is_owner && me.role === "admin") return ["user", "host", "agent", "moderator", "bd", "superintendent", "admin"];
  if (me.role === "admin") return target === "admin" ? [] : ["user", "host", "agent", "moderator", "bd", "superintendent"];
  if (me.role === "superintendent") return ["admin", "superintendent"].includes(target) ? [] : ["user", "host", "agent", "moderator", "bd"];
  if (me.role === "bd") return target === "user" ? ["user", "host"] : [];
  return [];
}

const ALL: RoleKey[] = ["superadmin", "admin", "superintendent", "bd", "moderator", "agent"];
const TOP: RoleKey[] = ["superadmin", "admin"];
const MGR: RoleKey[] = ["superadmin", "admin", "superintendent"];
const MODS: RoleKey[] = ["superadmin", "admin", "superintendent", "bd", "moderator"];
const OWN: RoleKey[] = ["superadmin"];

export type Page = { href: string; label: string; who: RoleKey[] };
export type Section = { key: string; name: string; art: ArtKey; group?: string; count?: "reports" | "topups"; pages: Page[] };

const p = (href: string, label: string, who: RoleKey[]): Page => ({ href, label, who });

export const SECTIONS: Section[] = [
  { key: "overview", name: "Overview", art: "trophycup", group: "MAIN", pages: [p("/", "Overview", MODS), p("/money/", "Money check", TOP), p("/game-income/", "Game income", MGR)] },
  { key: "users", name: "Users", art: "group", pages: [p("/users/", "All users", MODS), p("/verifications/", "ID checks", MGR), p("/levels/", "Levels & XP", OWN)] },
  { key: "rooms", name: "Live rooms", art: "vipmic", pages: [p("/rooms/", "Rooms", MODS), p("/templates/", "Covers & themes", MODS), p("/reels/", "Reels", MODS), p("/music/", "Music", MODS)] },
  { key: "reports", name: "Reports & bans", art: "flag", count: "reports", pages: [p("/reports/", "Reports & appeals", MODS), p("/flags/", "Review flags", MGR), p("/tickets/", "Support", MODS)] },
  { key: "topups", name: "Top-ups & agents", art: "coinstack", count: "topups", pages: [p("/topups/", "Coin stock", [...MGR, "agent"]), p("/orders/", "Top-up orders", [...MGR, "agent"]), p("/agents/", "Agents", [...MGR, "agent"]), p("/payments/", "Payments", MGR), p("/approvals/", "Approvals", MGR)] },
  { key: "finance", name: "Finance & payouts", art: "cash", group: "MONEY", pages: [p("/finance/", "This week", MGR), p("/room-support/", "Room support", MGR), p("/payouts/", "Withdrawals", MGR), p("/salary/", "Weekly salary", MGR), p("/host-salary/", "Host salary", MGR), p("/referrals/", "Referrals", MGR), p("/ledger/", "Coin ledger", MGR)] },
  { key: "coins", name: "Send coins", art: "coin", pages: [p("/coins/", "Send", [...TOP, "agent"]), p("/transfers/", "History", [...MGR, "agent"])] },
  { key: "staff", name: "Staff & roles", art: "shieldfam", group: "TEAM", pages: [p("/staff/", "Team", MODS), p("/hosts/", "Hosts", MGR), p("/bd/", "BD team", [...MGR, "bd"])] },
  { key: "store", name: "Store & gifts", art: "giftbox", group: "CONTENT", pages: [p("/store/", "Prices", TOP), p("/gifts/", "Gift catalog", TOP), p("/shop/", "Frames & entrances", TOP), p("/packs/", "Coin packs", TOP)] },
  { key: "broadcast", name: "Broadcast & banners", art: "megaphone", pages: [p("/broadcast/", "Broadcast", TOP), p("/homepage/", "Banners & layout", TOP)] },
  { key: "settings", name: "App settings", art: "tools", group: "SYSTEM", pages: [p("/settings/", "App and games", TOP), p("/settings/all/", "All settings", TOP), p("/features/", "Features", OWN)] },
  { key: "audit", name: "Audit log", art: "receipt", pages: [p("/audit/", "Audit log", OWN)] },
];
// agents only use the coin pages; an agent's "Send" and stock pages are listed above
export const EVERY = ALL;

const norm = (path: string) => (path.startsWith("/users/view") ? "/users/" : path);
export const sectionOf = (path: string) => SECTIONS.find((s) => s.pages.some((x) => x.href === norm(path)));
export const canOpen = (k: RoleKey, path: string) => !!sectionOf(path)?.pages.find((x) => x.href === norm(path) && x.who.includes(k));
export const homeOf = (k: RoleKey) => (k === "agent" ? "/topups/" : "/");
export const isFinance = (role?: string) => role === "admin" || role === "superintendent";

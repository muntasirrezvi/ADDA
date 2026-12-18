"use client";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from "react";
import { supabase } from "@/lib/supabase";

export type Role = "admin" | "superintendent" | "bd" | "moderator" | "agent";
type Me = { id: string; username: string; role: Role; is_owner?: boolean };
const MeCtx = createContext<Me | null>(null);
export const useMe = () => useContext(MeCtx);

type Toast = { id: number; text: string; bad?: boolean };
const ToastCtx = createContext<(text: string, bad?: boolean) => void>(() => {});
export const useToast = () => useContext(ToastCtx);

const NAV: [string, string, string][] = [
  ["/", "Dashboard", "M3 13h8V3H3zm10 8h8V11h-8zM3 21h8v-6H3zm10-18v6h8V3z"],
  ["/rooms/", "Rooms & homepage", "M4 5h16v10H4zM8 19h8"],
  ["/homepage/", "Banners & layout", "M3 5h18v6H3zm0 9h8v5H3zm10 0h8v5h-8z"],
  ["/templates/", "Covers & themes", "M4 4h16v16H4zM4 15l5-5 4 4 3-3 4 4"],
  ["/users/", "Users", "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm-8 9a8 8 0 0 1 16 0"],
  ["/topups/", "Top-up orders", "M12 2v20M5 9l7-7 7 7M4 21h16"],
  ["/payments/", "Payments", "M3 6h18v12H3zM3 10h18"],
  ["/ledger/", "Coin ledger", "M5 4h14v16H5zM9 8h6M9 12h6M9 16h3"],
  ["/gifts/", "Gifts", "M4 10h16v10H4zM2 7h20v3H2zM12 7v13"],
  ["/shop/", "Frames & crowns", "M3 8l4 4 5-7 5 7 4-4-2 11H5z"],
  ["/ids/", "Unique IDs", "M4 6h16v12H4zM8 10h3M8 14h6M15 10h1"],
  ["/mystery/", "Mystery boxes", "M4 10h16v10H4zM2 7h20v3H2zM12 7v13M10 14h.01M12 12a2 2 0 1 1 2 2"],
  ["/packs/", "Coin packs", "M12 3l9 5-9 5-9-5zM3 13l9 5 9-5"],
  ["/agents/", "Coin agents", "M16 11a3 3 0 1 0 0-6M8 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zm-6 9a6 6 0 0 1 12 0m4 0a6 6 0 0 0-3-5"],
  ["/reports/", "Reports", "M5 21V4h11l-1 4h5l-2 7H5"],
  ["/appeals/", "Ban appeals", "M12 3v18M5 7h14M7 7l-3 7a3 3 0 0 0 6 0zM17 7l-3 7a3 3 0 0 0 6 0z"],
  ["/support/", "Support tickets", "M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"],
  ["/verifications/", "Verifications", "M12 2l8 4v6c0 5-3.5 8.5-8 10-4.5-1.5-8-5-8-10V6zM8 12l3 3 5-6"],
  ["/payouts/", "Withdrawals", "M12 3v18M17 7H9.5a3 3 0 0 0 0 6h5a3 3 0 0 1 0 6H6"],
  ["/hosts/", "Hosts", "M12 2a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v4M8 22h8"],
  ["/flags/", "Review flags", "M5 21V4h11l-1 4h5l-2 7H5"],
  ["/transfers/", "Transfers", "M7 7h13l-3-3M17 17H4l3 3"],
  ["/reels/", "Reels", "M4 4h16v16H4zM10 9l5 3-5 3z"],
  ["/music/", "Music", "M9 18V5l11-2v13M9 18a3 3 0 1 1-6 0 3 3 0 0 1 6 0zm11-2a3 3 0 1 1-6 0 3 3 0 0 1 6 0z"],
  ["/broadcast/", "Broadcast", "M3 11l15-6v14L3 13zM7 13v5"],
  ["/settings/", "Settings", "M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"],
  ["/referrals/", "Referrals", "M16 11a4 4 0 1 0-8 0M3 21a9 9 0 0 1 18 0M19 8v6M16 11h6"],
  ["/salary/", "Weekly salary", "M3 6h18v12H3zM3 10h18M7 15h4"],
  ["/host-salary/", "Host salary", "M12 2a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3zM19 11a7 7 0 0 1-14 0M12 18v4"],
  ["/approvals/", "Payment approvals", "M9 12l2 2 4-4M12 3l8 4v5c0 5-3.5 8-8 9-4.5-1-8-4-8-9V7z"],
  ["/money/", "Money check", "M4 19V9M10 19V5M16 19v-7M22 19H2"],
  ["/levels/", "Levels & XP", "M12 2l3 6 6 .9-4.5 4.3 1 6.3L12 16.6 6.5 19.5l1-6.3L3 8.9 9 8z"],
  ["/game-income/", "Game income", "M6 12h4M8 10v4M15 13h.01M18 11h.01M17 4H7a5 5 0 0 0-5 5v6a5 5 0 0 0 5 5h10a5 5 0 0 0 5-5V9a5 5 0 0 0-5-5z"],
  ["/bd/", "BD team", "M3 17l6-6 4 4 8-8M15 7h6v6"],
  ["/staff/", "Staff & roles", "M12 2l8 4v6c0 5-3.5 8.5-8 10-4.5-1.5-8-5-8-10V6z"],
  ["/audit/", "Audit log", "M12 8v4l3 2M21 12a9 9 0 1 1-9-9"],
];

/** What each role may open. Admin sees everything. */
const MOD_PAGES = ["/", "/rooms/", "/homepage/", "/templates/", "/users/", "/gifts/", "/reports/", "/appeals/", "/support/", "/reels/", "/music/", "/broadcast/", "/staff/"];
const ROLE_PAGES: Record<Role, string[] | null> = {
  admin: null,
  // everything except the owner's settings and level rewards
  superintendent: NAV.map(([h]) => h).filter((h) => !["/settings/", "/levels/", "/ids/", "/mystery/"].includes(h)),
  // BD = moderator powers + their own team page
  bd: [...MOD_PAGES, "/bd/"],
  moderator: MOD_PAGES,
  agent: ["/topups/", "/agents/", "/transfers/"],
};
export const canOpen = (role: Role, path: string) => {
  const list = ROLE_PAGES[role];
  if (!list) return true;
  if (path.startsWith("/users/view")) return list.includes("/users/");
  return list.includes(path);
};
export const isFinance = (role?: Role) => role === "admin" || role === "superintendent";

/** Names shown for each role. */
export const ROLE_LABEL: Record<string, string> = {
  owner: "Super Admin", admin: "Admin", superintendent: "Superintendent", bd: "BD", moderator: "Moderator", agent: "Agent", host: "Host", user: "User",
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

const PUBLIC = ["/login/", "/privacy/", "/terms/", "/reset/"];

export function Icon({ d, size = 18 }: { d: string; size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d={d} />
    </svg>
  );
}

export default function Shell({ children }: { children: ReactNode }) {
  const path = usePathname();
  const router = useRouter();
  const [me, setMe] = useState<Me | null | undefined>(undefined);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [open, setOpen] = useState(false);

  const toast = useCallback((text: string, bad = false) => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t, { id, text, bad }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4200);
  }, []);

  useEffect(() => {
    const check = async () => {
      const { data } = await supabase.auth.getUser();
      if (!data.user) return setMe(null);
      const { data: p } = await supabase.from("profiles").select("id, username, role, is_owner").eq("id", data.user.id).single();
      setMe(p && ["admin", "superintendent", "bd", "moderator", "agent"].includes(p.role) ? (p as Me) : null);
    };
    check();
    const { data: sub } = supabase.auth.onAuthStateChange(() => check());
    return () => sub.subscription.unsubscribe();
  }, []);

  // a password-reset email that landed on the console's front page goes on to the reset page
  useEffect(() => {
    const h = window.location.hash + window.location.search;
    if (path !== "/reset/" && (h.includes("type=recovery") || (window.location.search.includes("code=") && h.includes("recovery")))) {
      const full = window.location.pathname;
      const base = full.endsWith(path) ? full.slice(0, full.length - path.length) : "";
      window.location.replace(base + "/reset/" + window.location.search + window.location.hash);
    }
  }, [path]);

  useEffect(() => {
    if (me === null && !PUBLIC.includes(path)) router.replace("/login/");
  }, [me, path, router]);
  useEffect(() => setOpen(false), [path]);
  // each role only sees its own part of the console
  useEffect(() => {
    if (me && !canOpen(me.role, path)) router.replace(me.role === "agent" ? "/topups/" : "/");
  }, [me, path, router]);

  const toastView = (
    <div className="toasts">{toasts.map((t) => <div key={t.id} className={"toast" + (t.bad ? " bad" : "")}>{t.text}</div>)}</div>
  );

  if (PUBLIC.includes(path)) return <ToastCtx.Provider value={toast}>{children}{toastView}</ToastCtx.Provider>;
  if (!me || !canOpen(me.role, path)) return <div className="center"><div className="spinner" /></div>;

  return (
    <MeCtx.Provider value={me}>
      <ToastCtx.Provider value={toast}>
        <div className="layout">
          <aside className={open ? "open" : ""}>
            <div className="brand">Adda<span>Console</span></div>
            <nav>
              {NAV.filter(([href]) => canOpen(me.role, href)).map(([href, label, d]) => (
                <Link key={href} href={href} className={path === href ? "on" : ""}><Icon d={d} />{label}</Link>
              ))}
            </nav>
            <div className="who">
              <div><b>{me.username}</b><small>{me.role}</small></div>
              <button className="ghost sm" onClick={() => supabase.auth.signOut()}>Sign out</button>
            </div>
          </aside>
          <div className="scrim" onClick={() => setOpen(false)} />
          <main>
            <button className="menu ghost" onClick={() => setOpen(true)} aria-label="Menu"><Icon d="M4 6h16M4 12h16M4 18h16" /></button>
            {children}
          </main>
        </div>
        {toastView}
      </ToastCtx.Provider>
    </MeCtx.Provider>
  );
}

/** Small helper so pages can run an action and show success / error toasts. */
export function useRun() {
  const toast = useToast();
  return useCallback(async (fn: () => Promise<unknown>, ok?: string) => {
    try {
      await fn();
      if (ok) toast(ok);
      return true;
    } catch (e) {
      toast((e as { message?: string })?.message || "Something went wrong", true);
      return false;
    }
  }, [toast]);
}

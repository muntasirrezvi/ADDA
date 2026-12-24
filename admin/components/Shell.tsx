"use client";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { supabase } from "@/lib/supabase";
import { A, type ArtKey } from "@/lib/art";
import { AskCtx, face, type Ask } from "./kit";
import { canOpen, homeOf, ROLE_LABEL, roleKey, SECTIONS, sectionOf, type Me } from "./roles";

export { giveableRoles, isFinance, ROLE_LABEL, roleKey } from "./roles";
export type { Role, Me } from "./roles";

const MeCtx = createContext<Me | null>(null);
export const useMe = () => useContext(MeCtx);

type Toast = { id: number; text: string; bad?: boolean };
const ToastCtx = createContext<(text: string, bad?: boolean) => void>(() => {});
export const useToast = () => useContext(ToastCtx);

const PUBLIC = ["/login/", "/privacy/", "/terms/", "/reset/"];
const FLOATERS: ArtKey[] = ["coin", "giftbox", "crystal", "rose", "star", "coinstack", "heart", "diamond"];

export function Backdrop() {
  return (
    <div className="bg" aria-hidden>
      <div className="blob b1" /><div className="blob b2" /><div className="blob b3" /><div className="bgrid" />
      {FLOATERS.map((k, i) => (
        <img key={k} className="flt" src={A[k]} alt="" style={{ left: `${(i * 13 + 5) % 95}%`, ["--s" as string]: `${30 + (i % 3) * 14}px`, ["--d" as string]: `${24 + i * 3}s`, ["--dl" as string]: `-${i * 4}s`, ["--b" as string]: `${i % 3 ? 0 : 2}px` }} />
      ))}
    </div>
  );
}

export default function Shell({ children }: { children: ReactNode }) {
  const path = usePathname();
  const router = useRouter();
  const [me, setMe] = useState<Me | null | undefined>(undefined);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [counts, setCounts] = useState<{ reports?: number; topups?: number }>({});
  const [q, setQ] = useState("");
  const [asking, setAsking] = useState<{ t: string; s: string; art: ArtKey; yes: () => void } | null>(null);
  const main = useRef<HTMLElement>(null);

  const toast = useCallback((text: string, bad = false) => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t, { id, text, bad }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4200);
  }, []);
  const ask = useCallback<Ask>((t, s, art, yes) => setAsking({ t, s, art, yes }), []);

  useEffect(() => {
    const check = async () => {
      const { data } = await supabase.auth.getUser();
      if (!data.user) return setMe(null);
      const { data: p } = await supabase.from("profiles").select("id, username, role, is_owner, avatar_url, avatar_preset").eq("id", data.user.id).single();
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

  const k = me ? roleKey(me) : null;
  useEffect(() => {
    if (me === null && !PUBLIC.includes(path)) router.replace("/login/");
  }, [me, path, router]);
  // each role only sees its own part of the console
  useEffect(() => {
    if (k && !PUBLIC.includes(path) && !canOpen(k, path)) router.replace(homeOf(k));
  }, [k, path, router]);
  useEffect(() => { main.current?.scrollTo(0, 0); }, [path]);

  // red numbers on the menu
  useEffect(() => {
    if (!me) return;
    let alive = true;
    (async () => {
      const [r, t] = await Promise.all([
        me.role === "agent" ? Promise.resolve({ count: 0 }) : supabase.from("reports").select("id", { count: "exact", head: true }).eq("status", "new"),
        supabase.from("topup_orders").select("id", { count: "exact", head: true }).eq("status", "submitted"),
      ]);
      if (alive) setCounts({ reports: r.count ?? 0, topups: t.count ?? 0 });
    })();
    return () => { alive = false; };
  }, [me, path]);

  // on phones every table turns into cards; each cell needs its column name
  useEffect(() => {
    const label = () => document.querySelectorAll("table").forEach((t) => {
      const h = [...t.querySelectorAll("thead th")].map((x) => x.textContent ?? "");
      t.querySelectorAll("tbody tr").forEach((r) => [...r.children].forEach((td, i) => { if (td.getAttribute("data-label") !== h[i]) td.setAttribute("data-label", h[i] ?? ""); }));
    });
    const o = new MutationObserver(label);
    o.observe(document.body, { childList: true, subtree: true });
    label();
    return () => o.disconnect();
  }, []);

  // cards lean towards the mouse
  useEffect(() => {
    const move = (e: PointerEvent) => {
      const c = (e.target as Element).closest?.(".tilt") as HTMLElement | null;
      document.querySelectorAll<HTMLElement>(".tilt").forEach((x) => { if (x !== c) x.style.transform = ""; });
      if (!c || e.pointerType !== "mouse") return;
      const r = c.getBoundingClientRect();
      const x = (e.clientX - r.left) / r.width - 0.5, y = (e.clientY - r.top) / r.height - 0.5;
      c.style.transform = `rotateX(${(-y * 6).toFixed(2)}deg) rotateY(${(x * 8).toFixed(2)}deg) translateZ(6px)`;
    };
    document.addEventListener("pointermove", move);
    return () => document.removeEventListener("pointermove", move);
  }, []);

  const toastView = (
    <div className="toasts">{toasts.map((t) => (
      <div key={t.id} className="toast on" role="status"><span style={{ fontSize: 24 }}>{t.bad ? "⚠️" : "✅"}</span><div><b>{t.bad ? "Not done" : "Done"}</b><small>{t.text}</small></div></div>
    ))}</div>
  );

  if (PUBLIC.includes(path)) return <ToastCtx.Provider value={toast}>{path === "/login/" && <Backdrop />}{children}{toastView}</ToastCtx.Provider>;
  if (!me || !k || !canOpen(k, path)) return <><Backdrop /><div className="center"><div className="spinner" /></div></>;

  const sec = sectionOf(path);
  const menu = SECTIONS.map((s) => ({ s, pages: s.pages.filter((x) => x.who.includes(k)) })).filter((x) => x.pages.length);
  const subs = sec?.pages.filter((x) => x.who.includes(k)) ?? [];
  const search = (e: React.FormEvent) => {
    e.preventDefault();
    const term = q.trim();
    if (!term) return;
    sessionStorage.setItem("adda-search", term);
    window.dispatchEvent(new Event("adda-search"));
    if (path !== "/users/") router.push("/users/");
  };

  return (
    <MeCtx.Provider value={me}>
      <ToastCtx.Provider value={toast}>
        <AskCtx.Provider value={ask}>
          <Backdrop />
          <div className="shell">
            <aside>
              <div className="brand"><img src={A.shieldfam} alt="" /><div><b>ADDA</b><small>STAFF CONSOLE</small></div></div>
              <div className="nav">
                {menu.map(({ s, pages }) => (
                  <div key={s.key} style={{ display: "contents" }}>
                    {s.group && <div className="sec">{s.group}</div>}
                    <button type="button" className={sec?.key === s.key ? "on" : ""} onClick={() => router.push(pages[0].href)}>
                      <img src={A[s.art]} alt="" />{s.name}
                      {!!(s.count && counts[s.count]) && <span className="ct">{counts[s.count]}</span>}
                    </button>
                  </div>
                ))}
              </div>
              <div className="me"><img src={face(me)} alt="" /><div style={{ minWidth: 0 }}><b>{me.username}</b><small>{ROLE_LABEL[k]}</small></div></div>
            </aside>
            <main ref={main}>
              <div className="top">
                <h1>{sec?.name}</h1>
                {canOpen(k, "/users/") && <form className="search" onSubmit={search}><span>🔎</span><input placeholder="Search users, rooms, IDs" value={q} onChange={(e) => setQ(e.target.value)} /></form>}
                <button type="button" className="btn ghost out" onClick={() => supabase.auth.signOut()}>Sign out</button>
              </div>
              {subs.length > 1 && <nav className="subtabs">{subs.map((x) => <Link key={x.href} href={x.href} className={path === x.href || (x.href === "/users/" && path.startsWith("/users/view")) ? "on" : ""}>{x.label}</Link>)}</nav>}
              {children}
            </main>
          </div>
          <div className={"modal" + (asking ? " on" : "")} onMouseDown={(e) => e.target === e.currentTarget && setAsking(null)}>
            {asking && (
              <div className="card box" role="alertdialog">
                <img src={A[asking.art]} alt="" />
                <h3>{asking.t}</h3><p>{asking.s}</p>
                <div className="acts" style={{ justifyContent: "center" }}>
                  <button type="button" className="btn ghost" onClick={() => setAsking(null)}>Cancel</button>
                  <button type="button" className="btn red" onClick={() => { const y = asking.yes; setAsking(null); y(); }}>Yes, do it</button>
                </div>
              </div>
            )}
          </div>
          {toastView}
        </AskCtx.Provider>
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

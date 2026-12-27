"use client";
// Small pieces the approved console design uses on many pages.
import { createContext, useContext, type ReactNode } from "react";
import { A, type ArtKey } from "@/lib/art";
import { ROLE_LABEL } from "./roles";

export const ROLE_GRAD: Record<string, string> = {
  superadmin: "linear-gradient(90deg,#ffd98a,#b8862f)", admin: "linear-gradient(90deg,#ff4f7b,#8b1f4f)",
  superintendent: "linear-gradient(90deg,#d98e04,#8a5a02)", bd: "linear-gradient(90deg,#22c39a,#1a8f6f)",
  moderator: "linear-gradient(90deg,#3d5ad6,#1f2f80)", agent: "linear-gradient(90deg,#1a8fd6,#0d4f8a)",
  host: "linear-gradient(90deg,#b27cff,#6b3fd1)", user: "#ffffff22",
};
export function RoleBadge({ role, plain }: { role: string; plain?: boolean }) {
  const k = role === "owner" ? "superadmin" : role;
  const label = k === "superadmin" ? "Super Admin" : ROLE_LABEL[k] ?? k;
  return <span className="rb" style={{ background: ROLE_GRAD[k], color: k === "superadmin" ? "#231604" : undefined }}>{k === "user" ? "User" : plain ? label : "Official " + label}</span>;
}

export function LockTag({ children }: { children: ReactNode }) {
  return <span className="lock"><img src={A.lock} alt="" />{children}</span>;
}

export function Denied({ children }: { children: ReactNode }) {
  return <div className="card denied"><img src={A.lock} alt="" /><h3 style={{ justifyContent: "center" }}>No access</h3><small className="muted">{children}</small></div>;
}

export function Nothing({ art = "star", children }: { art?: ArtKey; children: ReactNode }) {
  return <div className="empty"><img src={A[art]} alt="" />{children}</div>;
}

/** The floating-picture confirm box. */
export type Ask = (title: string, sub: string, art: ArtKey, yes: () => void) => void;
export const AskCtx = createContext<Ask>(() => {});
export const useAsk = () => useContext(AskCtx);

/** A person's picture: their own upload, or one of the six 3D faces. */
export function face(p: { avatar_url?: string | null; avatar_preset?: number | null; id?: string | null; username?: string | null }) {
  if (p.avatar_url && /^https?:/.test(p.avatar_url)) return p.avatar_url;
  let n = Number(p.avatar_preset ?? 0);
  if (p.avatar_preset == null) for (const c of p.id ?? p.username ?? "") n += c.charCodeAt(0);
  return [A.av0, A.av1, A.av2, A.av3, A.av4, A.av5][Math.abs(n) % 6];
}

export const short = (n: number | string | null | undefined) => {
  const v = Number(n ?? 0);
  const a = Math.abs(v);
  const u = a >= 1e12 ? 0 : a >= 1e9 ? 1e9 : a >= 1e6 ? 1e6 : a >= 1e3 ? 1e3 : 0;
  if (u && a % (u / 100) === 0 && (a / (u / 100)) % 10 === 9) return (v < 0 ? "-" : "") + (a / u).toFixed(2) + (u === 1e9 ? "B" : u === 1e6 ? "M" : "K");
  const f = (x: number) => (x >= 100 ? Math.round(x) : Math.round(x * 10) / 10).toString();
  return Math.abs(v) >= 1e9 ? f(v / 1e9) + "B" : Math.abs(v) >= 1e6 ? f(v / 1e6) + "M" : Math.abs(v) >= 1e3 ? f(v / 1e3) + "K" : String(Math.round(v));
};
export const taka = (n: number | string | null | undefined) => "৳ " + Math.round(Number(n ?? 0)).toLocaleString("en-US");
export const COINS_PER_TAKA = 100000 / 122;

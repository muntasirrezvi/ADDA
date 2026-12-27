"use client";
import { createClient } from "@supabase/supabase-js";

export const supabase = createClient(
  process.env.NEXT_PUBLIC_SUPABASE_URL || "https://example.supabase.co",
  process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || "public-anon-key",
);

/** Upload a file into an admin folder of a public bucket and return its public URL. */
export async function uploadPublic(bucket: string, file: File, folder = "admin"): Promise<string> {
  const ext = (file.name.split(".").pop() || "bin").toLowerCase();
  const path = `${folder}/${Date.now()}-${Math.random().toString(36).slice(2, 8)}.${ext}`;
  // .svga animations have no standard type; store them as plain binary
  const type = ext === "svga" ? "application/octet-stream" : file.type || "application/octet-stream";
  const { error } = await supabase.storage.from(bucket).upload(path, file, { upsert: false, contentType: type });
  if (error) throw error;
  return supabase.storage.from(bucket).getPublicUrl(path).data.publicUrl;
}

export async function rpc<T = unknown>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw error;
  return data as T;
}

/** Coins and diamonds the short way, like the app: 950, 12.5K, 1.25M, 4B, 2.1T (rounded down, never more than there is). */
export const fmt = (n: number | string | null | undefined) => {
  const v = Number(n ?? 0);
  const a = Math.abs(v);
  const sign = v < 0 ? "-" : "";
  const u = a >= 1e12 ? 0 : a >= 1e9 ? 1e9 : a >= 1e6 ? 1e6 : a >= 1e3 ? 1e3 : 0;
  if (u && a % (u / 100) === 0 && (a / (u / 100)) % 10 === 9) return sign + (a / u).toFixed(2) + (u === 1e9 ? "B" : u === 1e6 ? "M" : "K");
  const f = (x: number, s: string) => {
    const d = x >= 100 ? 0 : x >= 10 ? 1 : 2;
    const m = 10 ** d;
    return sign + String(Math.floor(x * m) / m) + s;
  };
  if (a >= 1e12) return f(a / 1e12, "T");
  if (a >= 1e9) return f(a / 1e9, "B");
  if (a >= 1e6) return f(a / 1e6, "M");
  if (a >= 1e3) return f(a / 1e3, "K");
  return v.toLocaleString("en-US");
};
/** The full number with commas, for when every coin matters. */
export const exact = (n: number | string | null | undefined) => Number(n ?? 0).toLocaleString("en-US");
export const when = (d?: string | null) => (d ? new Date(d).toLocaleString() : "—");
export const money = (n: number | string | null | undefined) =>
  "$" + Number(n ?? 0).toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

/** Largest amount one send can move: 1 quadrillion. The database stores whole numbers up to ~9.2 quintillion,
 *  so anything bigger (e.g. 99999999999999999999) used to fail with "invalid input syntax for type bigint". */
export const MAX_AMOUNT = 1_000_000_000_000_000;

/** Reads an amount typed in a box: whole numbers only, 0..MAX_AMOUNT (negative allowed when `signed`). */
export function amount(text: string, label: string, signed = false): number {
  const t = (text ?? "").trim().replace(/[,\s]/g, "");
  if (t === "") return 0;
  if (!(signed ? /^-?\d+$/ : /^\d+$/).test(t)) throw new Error(`${label}: type a whole number`);
  const n = Number(t);
  if (Math.abs(n) > MAX_AMOUNT) throw new Error(`${label}: too big. The most you can send at once is ${MAX_AMOUNT.toLocaleString()}`);
  return n;
}

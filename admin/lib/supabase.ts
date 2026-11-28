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
  const { error } = await supabase.storage.from(bucket).upload(path, file, { upsert: false, contentType: file.type });
  if (error) throw error;
  return supabase.storage.from(bucket).getPublicUrl(path).data.publicUrl;
}

export async function rpc<T = unknown>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) throw error;
  return data as T;
}

export const fmt = (n: number | string | null | undefined) => Number(n ?? 0).toLocaleString("en-US");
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

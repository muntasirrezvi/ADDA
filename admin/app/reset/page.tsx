"use client";
import { useEffect, useState } from "react";
import { supabase } from "@/lib/supabase";

/** Opened from the "reset your password" email. Anyone can use it; the email link signs them in for this one step. */
export default function Reset() {
  const [ready, setReady] = useState<boolean | null>(null);
  const [pw, setPw] = useState("");
  const [pw2, setPw2] = useState("");
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [err, setErr] = useState("");

  useEffect(() => {
    let alive = true;
    const look = async () => {
      // the link may carry ?code=… (newer emails) or #access_token=… (older ones)
      const code = new URLSearchParams(window.location.search).get("code");
      if (code) await supabase.auth.exchangeCodeForSession(code).catch(() => null);
      const { data } = await supabase.auth.getSession();
      if (alive) setReady(!!data.session);
    };
    const { data: sub } = supabase.auth.onAuthStateChange((ev, s) => { if (s && alive) setReady(true); });
    setTimeout(look, 300);
    return () => { alive = false; sub.subscription.unsubscribe(); };
  }, []);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    setErr("");
    if (pw.length < 8) return setErr("Use at least 8 characters.");
    if (pw !== pw2) return setErr("The two passwords are not the same.");
    setBusy(true);
    const { error } = await supabase.auth.updateUser({ password: pw });
    setBusy(false);
    if (error) return setErr(error.message);
    await supabase.auth.signOut();
    setDone(true);
  };

  return (
    <div className="login">
      <form className="card form" onSubmit={save}>
        <div className="brand" style={{ padding: 0 }}>Adda<span>New password</span></div>
        {done ? (
          <p>Your password is changed ✅<br />Open the Adda app and sign in with your email or phone and the new password.</p>
        ) : ready === null ? (
          <p className="muted">Checking your link…</p>
        ) : !ready ? (
          <p>This link has expired or was already used. In the Adda app tap <b>Forgot password?</b> again to get a new email.</p>
        ) : (
          <>
            <label className="field"><span className="lbl">New password</span><input type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="new-password" required /></label>
            <label className="field"><span className="lbl">Type it again</span><input type="password" value={pw2} onChange={(e) => setPw2(e.target.value)} autoComplete="new-password" required /></label>
            {err && <p style={{ color: "#e85a4a", margin: 0 }}>{err}</p>}
            <button className="gold" disabled={busy}>{busy ? "Saving…" : "Save new password"}</button>
          </>
        )}
      </form>
    </div>
  );
}

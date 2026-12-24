"use client";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { supabase } from "@/lib/supabase";
import { useToast } from "@/components/Shell";
import { A } from "@/lib/art";

export default function Login() {
  const [id, setId] = useState("");
  const [pw, setPw] = useState("");
  const [busy, setBusy] = useState(false);
  const toast = useToast();
  const router = useRouter();

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setBusy(true);
    let userId: string;
    if (id.includes("@")) {
      const { data, error } = await supabase.auth.signInWithPassword({ email: id.trim(), password: pw });
      if (error) { setBusy(false); return toast(error.message, true); }
      userId = data.user.id;
    } else {
      // phone sign-in goes through the login-phone function, which finds the account's email
      const { data, error } = await supabase.functions.invoke("login-phone", { body: { phone: id.trim(), password: pw } });
      if (error || !data?.access_token) { setBusy(false); return toast("Wrong phone number or password", true); }
      const { error: e2 } = await supabase.auth.setSession({ access_token: data.access_token, refresh_token: data.refresh_token });
      if (e2) { setBusy(false); return toast(e2.message, true); }
      userId = data.user.id;
    }
    const { data: p } = await supabase.from("profiles").select("role").eq("id", userId).single();
    if (!p || !["admin", "superintendent", "bd", "moderator", "agent"].includes(p.role)) {
      await supabase.auth.signOut();
      setBusy(false);
      return toast("This account is not staff (admin, manager, BD, moderator or coin agent)", true);
    }
    router.replace("/");
  };

  return (
    <div id="login">
      <form className="card lbox" onSubmit={submit}>
        <img src={A.shieldfam} alt="" className="lic" />
        <h2>Adda Staff Console</h2>
        <p>For the Adda team only. Not available inside the app.</p>
        <label>Work email or phone<input value={id} onChange={(e) => setId(e.target.value)} autoComplete="username" required /></label>
        <label>Password<input type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="current-password" required /></label>
        <button className="btn gold" disabled={busy} style={{ width: "100%", marginTop: 6 }}>{busy ? "Signing in…" : "Sign in securely"}</button>
        <small>🔒 Staff actions are saved in the audit log.</small>
      </form>
    </div>
  );
}

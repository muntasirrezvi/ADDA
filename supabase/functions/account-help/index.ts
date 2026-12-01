// Account help.
//  POST { action: "forgot", email? | phone? }            -> sends the password reset email (phone finds the email on the account)
//  POST { action: "owner_password", user_id, password }  -> the owner sets a new password for someone (Authorization: owner)
//  POST { action: "owner_delete", user_id, reason? }     -> the owner deletes an account (Authorization: owner)
// Passwords are never stored or shown anywhere; they can only be replaced.
import { createClient } from "npm:@supabase/supabase-js@2";
import { adminClient, env, HttpError, json, requireUser, serve, userClient } from "../_shared/util.ts";

const RESET_URL = Deno.env.get("RESET_URL") || "https://muntasirrezvi.github.io/ADDA/reset/";
const normalize = (p: string) => p.replace(/[\s\-()]/g, "");
const mask = (e: string) => (e.includes("@") ? e[0] + "***" + e.slice(e.indexOf("@")) : e);

async function requireOwner(req: Request) {
  const u = await requireUser(req);
  const { data } = await adminClient().from("profiles").select("is_owner, role").eq("id", u.id).maybeSingle();
  if (!data?.is_owner || data.role !== "admin") throw new HttpError(403, "Only the owner can do this");
  return u;
}

serve(async (req) => {
  const body = await req.json().catch(() => ({}));
  const action = String(body.action ?? "");

  if (action === "forgot") {
    let email = String(body.email ?? "").trim().toLowerCase();
    if (!email && body.phone) {
      const { data } = await adminClient().from("profile_private").select("email").eq("phone", normalize(String(body.phone))).maybeSingle();
      email = String(data?.email ?? "");
      if (!email) throw new HttpError(400, "No account uses this phone number. Try your email.");
    }
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new HttpError(400, "Enter your email or phone number");
    const anon = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), { auth: { persistSession: false } });
    const { error } = await anon.auth.resetPasswordForEmail(email, { redirectTo: RESET_URL });
    if (error) {
      if (/rate|limit|seconds/i.test(error.message)) throw new HttpError(429, "Too many reset emails right now. Please try again in a little while.");
      throw new HttpError(400, error.message);
    }
    return json({ sent: true, to: mask(email) });
  }

  if (action === "owner_password") {
    const owner = await requireOwner(req);
    const id = String(body.user_id ?? "");
    const pw = String(body.password ?? "");
    if (pw.length < 8) throw new HttpError(400, "The new password must be at least 8 characters");
    const admin = adminClient();
    const { data: p } = await admin.from("profiles").select("username, is_owner").eq("id", id).maybeSingle();
    if (!p) throw new HttpError(404, "User not found");
    if (p.is_owner && id !== owner.id) throw new HttpError(403, "The owner's password can only be changed by the owner");
    const { error } = await admin.auth.admin.updateUserById(id, { password: pw });
    if (error) throw new HttpError(400, error.message);
    await admin.from("audit_log").insert({ actor_id: owner.id, action: "owner_set_password", target: id, meta: { username: p.username } });
    await admin.from("notifications").insert({ user_id: id, title: "Your password was changed", body: "The Adda team set a new password for your account. Use it next time you sign in.", data: { type: "account" } });
    return json({ ok: true });
  }

  if (action === "owner_delete") {
    await requireOwner(req);
    const id = String(body.user_id ?? "");
    // the database checks again that the caller is the owner and marks the account deleted
    const { error } = await userClient(req).rpc("owner_delete_account", { p_user: id, p_reason: body.reason ?? null });
    if (error) throw new HttpError(400, error.message);
    const admin = adminClient();
    await admin.from("devices").delete().eq("user_id", id);
    // they can no longer sign in
    await admin.auth.admin.updateUserById(id, { ban_duration: "876000h" });
    return json({ ok: true });
  }

  throw new HttpError(400, "Unknown action");
});

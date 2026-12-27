// Account help.
//  POST { action: "forgot", email? | phone? }            -> sends the password reset email (phone finds the email on the account)
//  POST { action: "owner_password", user_id, password }  -> the owner sets a new password for someone (Authorization: owner)
//  POST { action: "reset_code", email? | phone?, code, password } -> new password with the code from that email
//  POST { action: "owner_edit", user_id, username, bio, country, email, phone } -> the owner changes someone's account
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

/** The email on an account, from what the person typed (email or phone). */
async function emailOf(body: Record<string, unknown>) {
  let email = String(body.email ?? "").trim().toLowerCase();
  if (!email && body.phone) {
    const { data } = await adminClient().from("profile_private").select("email").eq("phone", normalize(String(body.phone))).maybeSingle();
    email = String(data?.email ?? "");
    if (!email) throw new HttpError(400, "No account uses this phone number. Try your email.");
  }
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new HttpError(400, "Enter your email or phone number");
  return email;
}

serve(async (req) => {
  const body = await req.json().catch(() => ({}));
  const action = String(body.action ?? "");

  if (action === "forgot") {
    const email = await emailOf(body);
    const anon = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), { auth: { persistSession: false } });
    const { error } = await anon.auth.resetPasswordForEmail(email, { redirectTo: RESET_URL });
    if (error) {
      if (/rate|limit|seconds/i.test(error.message)) throw new HttpError(429, "Too many reset emails right now. Please try again in a little while.");
      if (/timeout|deadline|sending|smtp/i.test(`${error.message} ${error.status ?? ""}`)) throw new HttpError(503, "The email could not be sent. Please try again, or ask support to reset your password.");
      throw new HttpError(400, error.message);
    }
    return json({ sent: true, to: mask(email) });
  }

  if (action === "reset_code") {
    const email = await emailOf(body);
    const code = String(body.code ?? "").replace(/\s/g, "");
    const pw = String(body.password ?? "");
    if (!/^\d{6,10}$/.test(code)) throw new HttpError(400, "Enter the code from the email");
    if (pw.length < 8) throw new HttpError(400, "The new password must be at least 8 characters");
    const anon = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), { auth: { persistSession: false } });
    const { data, error } = await anon.auth.verifyOtp({ email, token: code, type: "recovery" });
    if (error || !data.user) throw new HttpError(400, "Wrong or old code. Ask for a new one.");
    const { error: e2 } = await adminClient().auth.admin.updateUserById(data.user.id, { password: pw });
    if (e2) throw new HttpError(400, e2.message);
    return json({ ok: true });
  }

  if (action === "owner_edit") {
    const owner = await requireOwner(req);
    const id = String(body.user_id ?? "");
    const username = String(body.username ?? "").trim();
    const bio = String(body.bio ?? "").trim();
    const country = String(body.country ?? "").trim().toUpperCase() || null;
    const email = String(body.email ?? "").trim().toLowerCase();
    const phone = normalize(String(body.phone ?? "")) || null;
    if (username.length < 3 || username.length > 20) throw new HttpError(400, "The name must be 3 to 20 letters");
    if (bio.length > 120) throw new HttpError(400, "The bio can be up to 120 letters");
    if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new HttpError(400, "That email does not look right");
    const admin = adminClient();
    const { data: p } = await admin.from("profiles").select("is_owner").eq("id", id).maybeSingle();
    if (!p) throw new HttpError(404, "User not found");
    if (p.is_owner && id !== owner.id) throw new HttpError(403, "Only that owner can change this account");
    const { data: had } = await admin.auth.admin.getUserById(id);
    if (email && email !== had.user?.email?.toLowerCase()) {
      const { error } = await admin.auth.admin.updateUserById(id, { email, email_confirm: true });
      if (error) throw new HttpError(400, error.message);
    }
    const priv: Record<string, unknown> = {};
    const { data: old } = await admin.from("profile_private").select("email, phone").eq("id", id).maybeSingle();
    if (email && email !== old?.email) priv.email = email;
    if (phone !== (old?.phone ?? null)) priv.phone = phone;
    if (Object.keys(priv).length) {
      const { error } = await admin.from("profile_private").update(priv).eq("id", id);
      if (error) throw new HttpError(400, /duplicate/i.test(error.message) ? "Another account already uses that phone number" : error.message);
    }
    const { error } = await admin.from("profiles").update({ username, bio, country }).eq("id", id);
    if (error) throw new HttpError(400, error.message);
    await admin.from("audit_log").insert({ actor_id: owner.id, action: "owner_edit_account", target: id, meta: { username, changed: Object.keys(priv) } });
    return json({ ok: true });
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

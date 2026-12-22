// Edge Function accept-invite: maakt een account aan voor wie een geldige uitnodiging heeft.
// Aanmelden staat in Supabase uit; dit is de enige weg naar een nieuw account.
// Aanroepen zonder login (verify_jwt uit): de geheime uitnodigingstoken is het bewijs.
// Verzoek:  POST {"token": "<64 hex>", "password": "<min. 8 tekens>", "email": "<alleen bij een link zonder e-mailadres>",
//                 "naam": "<optioneel: de gebruikersnaam met hoofdletters, zoals die getoond wordt>"}
// Antwoord: {"ok": true, "email": "...", "project_slug": "..."|null}  of  {"error": "..."}

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

export async function handle(req, admin) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json({ error: "Alleen POST." }, 405);

  let body;
  try { body = await req.json(); } catch { return json({ error: "Ongeldig verzoek." }, 400); }
  const token = String(body?.token ?? "");
  const password = String(body?.password ?? "");
  if (!/^[0-9a-f]{64}$/.test(token)) return json({ error: "Deze uitnodiging bestaat niet." }, 404);
  if (password.length < 8) return json({ error: "Kies een wachtwoord van minstens 8 tekens." }, 400);
  if (password.length > 72) return json({ error: "Kies een wachtwoord van hoogstens 72 tekens." }, 400);

  const { data: inv, error } = await admin.from("invitations")
    .select("id, email, event_id, expires_at, accepted_at, events(slug)").eq("token", token).maybeSingle();
  if (error) return json({ error: "Er ging iets mis. Probeer het later opnieuw." }, 500);
  if (!inv) return json({ error: "Deze uitnodiging bestaat niet." }, 404);
  if (inv.accepted_at || new Date(inv.expires_at) <= new Date()) {
    return json({ error: "Deze uitnodiging is verlopen of al gebruikt. Vraag om een nieuwe." }, 410);
  }

  // Een link zonder e-mailadres: de uitgenodigde vult het zelf in. Anders geldt het uitgenodigde adres.
  const openLink = !inv.email;
  const email = openLink ? String(body?.email ?? "").trim().toLowerCase() : inv.email;
  // Een gebruikersnaam komt binnen als naam@zatteschoep.invalid (Supabase kent alleen e-mail; daar gaat nooit mail heen).
  if (openLink && (email.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email))) {
    return json({ error: "Kies een gebruikersnaam." }, 400);
  }
  if (openLink && email.endsWith("@zatteschoep.invalid") && !/^[a-z0-9][a-z0-9._-]{1,29}@/.test(email)) {
    return json({ error: "Kies een gebruikersnaam van 2 tot 30 tekens: letters, cijfers, punt, streepje of liggend streepje." }, 400);
  }

  // De naam zoals die getoond wordt (Maarten), alleen als die op de gebruikersnaam (maarten) past.
  const local = email.endsWith("@zatteschoep.invalid") ? email.slice(0, email.indexOf("@")) : "";
  const naamIn = String(body?.naam ?? "").trim();
  const naam = local && naamIn.toLowerCase() === local ? naamIn : local;

  // De uitnodiging eerst claimen, zodat twee keer tegelijk versturen geen twee accounts geeft.
  const claimedAt = new Date().toISOString();
  const { data: claimed, error: claimErr } = await admin.from("invitations")
    .update({ accepted_at: claimedAt }).eq("id", inv.id).is("accepted_at", null).select("id");
  if (claimErr) return json({ error: "Er ging iets mis. Probeer het later opnieuw." }, 500);
  if (!claimed || !claimed.length) return json({ error: "Deze uitnodiging is al gebruikt." }, 410);

  const { data: made, error: createErr } = await admin.auth.admin.createUser({
    email, password, email_confirm: true, ...(naam ? { user_metadata: { naam } } : {}),
  });
  if (createErr || !made?.user) {
    await admin.from("invitations").update({ accepted_at: null }).eq("id", inv.id);
    const msg = createErr?.message || "";
    if (/already|registered|exists/i.test(msg)) {
      return json({ error: openLink
        ? "Deze gebruikersnaam is al in gebruik. Kies een andere, of log in als dit jouw account is."
        : "Dit account bestaat al. Log in met je wachtwoord." }, 409);
    }
    if (/password/i.test(msg)) return json({ error: "Dit wachtwoord wordt niet geaccepteerd: " + msg }, 400);
    return json({ error: "Account maken mislukte. Probeer het later opnieuw." }, 500);
  }

  await admin.from("invitations").update({ accepted_by: made.user.id, email }).eq("id", inv.id);
  if (inv.event_id) {
    await admin.from("project_members")
      .upsert({ event_id: inv.event_id, user_id: made.user.id, role: "member" }, { onConflict: "event_id,user_id", ignoreDuplicates: true });
  }
  return json({ ok: true, email, project_slug: inv.events?.slug ?? null });
}

if (typeof Deno !== "undefined") {
  const { createClient } = await import("npm:@supabase/supabase-js@2");
  const admin = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  Deno.serve((req) => handle(req, admin));
}

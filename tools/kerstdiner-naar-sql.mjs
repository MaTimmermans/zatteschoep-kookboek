// Zet de gegevens uit het oude, statische kerstdiner-draaiboek (archief/kerstdiner-origineel.html)
// om naar SQL voor Supabase: supabase/kerstdiner-seed.sql.
//
//   node tools/kerstdiner-naar-sql.mjs
//
// De SQL bevat één JSON-blok met alle gegevens en zet dat om naar rijen. De id's worden in de database
// afgeleid van namen (md5), dus opnieuw draaien werkt bestaande rijen bij zonder je vinkjes of
// gastenaantallen kwijt te raken.
import { readFileSync, writeFileSync } from "node:fs";
import vm from "node:vm";

const ROOT = new URL("..", import.meta.url);
const html = readFileSync(new URL("archief/kerstdiner-origineel.html", ROOT), "utf8");
const script = html.slice(html.indexOf("<script>\n/* ---------- data") + 8, html.lastIndexOf("</script>"));
const dataPart = script.slice(0, script.indexOf("/* ---------- state"));
const equipPart = script.slice(script.indexOf("const EQUIP="), script.indexOf("function vEquipment"));
const D = vm.runInNewContext(dataPart + equipPart +
  ";({ALL_COURSES,ALL_COMPS,PORTIONS,WEIGHTS,PARKED,EXTRA_WINES,DESSERT_IDEAS,DESSERT_NOTES,EQUIP,OVENPLAN})");
const EVENT = "kerstdiner";

// ---------- ingrediënten ----------
const ingredients = new Map();
for (const c of D.ALL_COMPS) for (const x of c.ing) {
  const name = x.k || x.n, cur = ingredients.get(name);
  if (cur) {
    if (cur.category !== x.c) throw new Error(`Ingrediënt ${name} heeft twee categorieën: ${cur.category} / ${x.c}`);
    if (x.pack && cur.pack_size && cur.pack_size !== x.pack.size) throw new Error(`Ingrediënt ${name} heeft twee verpakkingen`);
  }
  const g = cur || { name, category: x.c, pack_size: null, pack_name: null, pack_plural: null };
  if (x.pack) Object.assign(g, { pack_size: x.pack.size, pack_name: x.pack.name, pack_plural: x.pack.pl });
  ingredients.set(name, g);
}

// ---------- recepten ----------
const recipes = D.ALL_COMPS.map(c => {
  const seen = new Set();
  return {
    slug: c.id, title: c.name, about: c.about, yield_qty: c.yld[0], yield_text: c.yld[1], yield_scope: c.yld[2],
    equipment: c.equip, steps: c.steps, veg_note: c.veg, preg_note: c.preg,
    // key maakt de id van een ingrediëntregel: houd hem gelijk, anders raken bestaande vinkjes los.
    ing: c.ing.map(x => {
      const key = `${x.n}:${x.s}:${x.opt ? 1 : 0}`;
      if (seen.has(key)) throw new Error("Dubbele ingrediëntregel in " + c.id + ": " + x.n);
      seen.add(key);
      const name = x.k || x.n;
      return { key, ingredient: name, label: x.n === name ? null : x.n, qty: x.q, unit: x.u, scope: x.s, optional: !!x.opt };
    }),
    plan: c.plan.map(([day, task]) => ({ day, task }))
  };
});

// ---------- het draaiboek ----------
const details = {
  menu_intro: "Bijna alles op dit menu wordt één tot vier dagen van tevoren gemaakt, dus de avond zelf is vooral opwarmen, krokant maken en opmaken. Open een gang voor de onderdelen, en een onderdeel voor het volledige recept, de timing en de eigen boodschappenlijst.",
  planning_intro: "D0 is de dag van het diner. De drukste voorbereidingsdagen zijn D-3 (confit en jus) en D-1 (de meeste garnituren en bijgerechten). D-1 is een volle dag, dus begin vroeg.",
  service_callout: "**Ovens tijdens het diner.** De gougères bij binnenkomst en de rösti volgen elkaar op in twee ovens, en het hoofdgerecht heeft twee ovens tegelijk nodig. De ovenplanning per minuut staat op de pagina [Keukenspullen](#equipment).",
  equipment_intro: "Op de voorbereidingsdagen heb je maar één oven nodig. Op de avond zelf heeft het hoofdgerecht meerdere ovens tegelijk nodig. Met gewone ovens thuis betekent dat minstens twee, en drie is veiliger.",
  verdict: [
    { label: "Minimaal", big: "2 ovens", text: "Eend en venkel hebben allebei 220 °C nodig, maar 20 eendenbouten vullen in hun eentje al twee richels van een oven thuis. De venkel heeft tegelijk nog 2–3 schalen nodig." },
    { label: "Aangeraden", big: "3 ovens", text: "De derde oven verwarmt de soepkommen en dinerborden op 70 °C, en is reserve als het eendenvel langer nodig heeft of een oven ongelijk verwarmt." }],
  oven_intro: "T0 is het moment dat de gougères bij binnenkomst rondgaan. De tijden gaan uit van ongeveer 30–40 minuten per gang; schuif de rijen op als jullie tempo anders is. Gearceerde rijen zijn de drukke momenten. Een oven thuis heeft 15–20 minuten nodig om op te warmen, dus begin op tijd.",
  oven_columns: ["Oven A", "Oven B", "Oven C (borden)"],
  oven_plan: D.OVENPLAN.map(([t,a,b,c,note,peak]) => ({ t, ovens: [a,b,c], note, peak })),
  two_ovens: ["Verwarm de kommen en borden in de vaatwasser op een kort heet programma, of met heet water.",
    "Fris de gougères op in oven B en maak de rösti krokant in oven A, zoals in de tabel.",
    "Probeer de venkel niet bij de eend te passen. Twee braadsleden eend op twee richels vullen een oven thuis al."],
  oven_prep: [
    { day: "D-3", text: "De eendenconfit op 130 °C, 2½–3 uur, twee schalen op twee richels. De oven is de hele middag bezet." },
    { day: "D-2", text: "Gougères, 200 °C, ongeveer 35 min, twee bakplaten. Daarna de [tomaten](#tomato-tartare) op 100 °C, 1½–2½ uur, twee bakplaten op twee richels." },
    { day: "D-1", text: "Parmezaanse tuiles, 180 °C, 7 min, daarna de venkel op 190 °C, ongeveer 50 min. Drie schalen venkel passen zelden in één oven thuis: gebruik een tweede oven of rooster in twee rondes." },
    { day: "D0-afternoon", text: "Briochevingers, 180 °C, 6–8 min ([tomatentartaar](#tomato-tartare))." }],
  // qty: "#" = gasten + 2, "W" = aantal wijndrinkers
  equipment: D.EQUIP.map(([cat, items]) => ({ cat, items: items.map(([name, qty, note, uses]) => ({ name, qty, note, uses })) }))
};
const courses = D.ALL_COURSES.map(k => {
  const parked = D.PARKED.includes(k.n);
  return {
    position: k.n, title: k.title, description: k.desc, portion: D.PORTIONS[k.n], weight: D.WEIGHTS[k.n], wine: k.wine, parked,
    placeholder: parked ? {
      title: "Dessert", eyebrow: "gemaakt door iemand anders",
      text: "Het dessert wordt gemaakt door iemand anders, die ook bepaalt wat het wordt. Het staat niet in de planning, de keukenspullen of de boodschappenlijst. Hieronder staan smaakrichtingen die bij de rest van het menu passen, elk met een bijpassende wijn.",
      ideas: D.DESSERT_IDEAS.map(([title, text, wine]) => ({ title, text, wine })),
      notes: D.DESSERT_NOTES,
      wine: { name: D.EXTRA_WINES[0].name, for: D.EXTRA_WINES[0].for, ml: D.EXTRA_WINES[0].ml, note: "Af te stemmen zodra het dessert bekend is." }
    } : null,
    recipes: D.ALL_COMPS.filter(c => c.course === k.n).map(c => c.id)
  };
});

const seed = { event: { slug: EVENT, title: "Kerstdiner", details }, ingredients: [...ingredients.values()], recipes, courses };
const payload = JSON.stringify(seed);
if (payload.includes("$seed$")) throw new Error("De gegevens bevatten $seed$");

const sql = `-- Kerstdiner-draaiboek: gegenereerd door tools/kerstdiner-naar-sql.mjs. Niet met de hand bewerken.
-- Voer dit uit NA draaiboek.sql en projecten.sql. Opnieuw draaien werkt de gegevens bij; vinkjes en gastenaantallen blijven staan.
-- Id's: md5('zatteschoep:<soort>:<naam>')::uuid, zodat ze bij elke run gelijk zijn.
with s as (select $seed$${payload}$seed$::jsonb as j),

ing as (
  insert into public.ingredients (id,name,category,pack_size,pack_name,pack_plural)
  select md5('zatteschoep:ing:'||x.name)::uuid, x.name, x.category, x.pack_size, x.pack_name, x.pack_plural
  from s, jsonb_to_recordset(s.j->'ingredients') as x(name text, category text, pack_size numeric, pack_name text, pack_plural text)
  on conflict (name) do update set category=excluded.category, pack_size=excluded.pack_size, pack_name=excluded.pack_name, pack_plural=excluded.pack_plural
  returning id, name),

rec as (
  insert into public.recipes (id,slug,title,about,yield_qty,yield_text,yield_scope,equipment,steps,tags,ingredients,ingredients_source,servings,veg_note,preg_note,updated_at)
  select md5('zatteschoep:recipe:'||x.slug)::uuid, x.slug, x.title, x.about, x.yield_qty, x.yield_text, x.yield_scope,
    array(select jsonb_array_elements_text(x.equipment)), array(select jsonb_array_elements_text(x.steps)),
    array[s.j->'event'->>'slug'], '{}', 'structured', 4, x.veg_note, x.preg_note, now()
  from s, jsonb_to_recordset(s.j->'recipes') as x(slug text, title text, about text, yield_qty numeric, yield_text text, yield_scope text,
    equipment jsonb, steps jsonb, veg_note text, preg_note text)
  on conflict (id) do update set slug=excluded.slug, title=excluded.title, about=excluded.about, yield_qty=excluded.yield_qty,
    yield_text=excluded.yield_text, yield_scope=excluded.yield_scope, equipment=excluded.equipment, steps=excluded.steps,
    veg_note=excluded.veg_note, preg_note=excluded.preg_note, ingredients_source='structured', updated_at=now()
  returning id),

ri_src as (
  select md5('zatteschoep:ri:'||(r->>'slug')||':'||(i->>'key'))::uuid as id, md5('zatteschoep:recipe:'||(r->>'slug'))::uuid as recipe_id,
    md5('zatteschoep:ing:'||(i->>'ingredient'))::uuid as ingredient_id, (p - 1)::int as position, i->>'label' as label,
    (i->>'qty')::numeric as qty, i->>'unit' as unit, i->>'scope' as scope, (i->>'optional')::boolean as optional
  from s, jsonb_array_elements(s.j->'recipes') r, jsonb_array_elements(r->'ing') with ordinality as t(i, p)),

ri as (
  insert into public.recipe_ingredients (id,recipe_id,ingredient_id,position,label,qty,unit,scope,optional)
  select * from ri_src where (select count(*) from rec) > 0 and (select count(*) from ing) > 0
  on conflict (id) do update set ingredient_id=excluded.ingredient_id, position=excluded.position, label=excluded.label,
    qty=excluded.qty, unit=excluded.unit, scope=excluded.scope, optional=excluded.optional
  returning id),

pl_src as (
  select md5('zatteschoep:plan:'||(r->>'slug')||':'||(pl->>'day')||':'||(p - 1))::uuid as id, md5('zatteschoep:recipe:'||(r->>'slug'))::uuid as recipe_id,
    (p - 1)::int as position, pl->>'day' as day, pl->>'task' as task
  from s, jsonb_array_elements(s.j->'recipes') r, jsonb_array_elements(r->'plan') with ordinality as t(pl, p)),

pl as (
  insert into public.recipe_plan (id,recipe_id,position,day,task)
  select * from pl_src where (select count(*) from rec) > 0
  on conflict (id) do update set position=excluded.position, day=excluded.day, task=excluded.task
  returning id),

ev as (
  insert into public.events (id,slug,title,details,created_by)
  select md5('zatteschoep:event:'||(s.j->'event'->>'slug'))::uuid, s.j->'event'->>'slug', s.j->'event'->>'title', s.j->'event'->'details',
    coalesce(auth.uid(), (select id from auth.users order by created_at limit 1)) from s
  on conflict (slug) do update set title=excluded.title, details=excluded.details, updated_at=now()
  returning id, slug),

co as (
  insert into public.event_courses (id,event_id,position,title,description,portion,weight,wine,parked,placeholder)
  select md5('zatteschoep:course:'||ev.slug||':'||x.position)::uuid, ev.id, x.position, x.title, x.description, x.portion, x.weight, x.wine, x.parked,
    nullif(x.placeholder, 'null'::jsonb)
  from s, ev, jsonb_to_recordset(s.j->'courses') as x(position int, title text, description text, portion text, weight jsonb, wine jsonb, parked boolean, placeholder jsonb)
  on conflict (event_id, position) do update set title=excluded.title, description=excluded.description, portion=excluded.portion,
    weight=excluded.weight, wine=excluded.wine, parked=excluded.parked, placeholder=excluded.placeholder
  returning id, position),

cr as (
  insert into public.course_recipes (course_id,recipe_id,position)
  select co.id, md5('zatteschoep:recipe:'||slug)::uuid, (p - 1)::int
  from s, jsonb_array_elements(s.j->'courses') c join co on co.position = (c->>'position')::int,
    jsonb_array_elements_text(c->'recipes') with ordinality as t(slug, p)
  where (select count(*) from rec) > 0
  on conflict (course_id, recipe_id) do update set position=excluded.position
  returning course_id),

-- Regels die niet meer in de gegevens staan, weghalen (alleen bij deze recepten).
del_ri as (
  delete from public.recipe_ingredients d
  where d.recipe_id in (select md5('zatteschoep:recipe:'||(r->>'slug'))::uuid from s, jsonb_array_elements(s.j->'recipes') r)
    and d.id not in (select id from ri_src)
  returning d.id),
del_pl as (
  delete from public.recipe_plan d
  where d.recipe_id in (select md5('zatteschoep:recipe:'||(r->>'slug'))::uuid from s, jsonb_array_elements(s.j->'recipes') r)
    and d.id not in (select id from pl_src)
  returning d.id)

select (select count(*) from ing) as ingredienten, (select count(*) from rec) as recepten, (select count(*) from ri) as ingredientregels,
  (select count(*) from pl) as planningstaken, (select count(*) from co) as gangen, (select count(*) from cr) as koppelingen,
  (select count(*) from del_ri) + (select count(*) from del_pl) as verwijderd;
`;
writeFileSync(new URL("supabase/kerstdiner-seed.sql", ROOT), sql);
console.log(`Klaar: ${ingredients.size} ingrediënten, ${recipes.length} recepten, ${recipes.reduce((t, r) => t + r.ing.length, 0)} ingrediëntregels, ` +
  `${recipes.reduce((t, r) => t + r.plan.length, 0)} planningstaken, ${courses.length} gangen. ${sql.length} tekens.`);

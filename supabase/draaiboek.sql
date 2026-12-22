-- ZatteSchoep Kookboek: draaiboeken (zoals het kerstdiner) met recepten, ingrediënten, planning en afvinklijsten.
-- Voer dit uit NA schema.sql: Supabase > SQL Editor > New query, plakken, Run.
-- Je kunt het veilig opnieuw draaien; bestaande gegevens blijven staan.

-- ---------- ingrediënten: één rij per product dat je koopt ----------
create table if not exists public.ingredients (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,          -- naam op de boodschappenlijst, bijv. "Eieren"
  category    text not null default 'Overig', -- winkelafdeling, bijv. "Zuivel & eieren"
  pack_size   numeric,                       -- verpakking: 750 (ml) per fles, 10 tenen per bol, ...
  pack_name   text,                          -- "fles"
  pack_plural text,                          -- "flessen"
  created_at  timestamptz not null default now()
);

-- ---------- recepten: de bestaande tabel krijgt velden voor gestructureerde recepten ----------
alter table public.recipes
  add column if not exists slug        text,
  add column if not exists about       text   not null default '',
  add column if not exists yield_qty   numeric,
  add column if not exists yield_text  text   not null default '',
  add column if not exists yield_scope text   not null default 'all',
  add column if not exists equipment   text[] not null default '{}',
  add column if not exists veg_note    text   not null default '',
  add column if not exists preg_note   text   not null default '';
create unique index if not exists recipes_slug_key on public.recipes (slug);

-- Voor wie een regel geldt. all = iedereen, nonveg = vleeseters, veg = vegetariërs, preg = zwangeren,
-- nonpreg = niet-zwangeren, std = wie het origineel eet (niet veg, niet zwanger), vp = vegetariërs + zwangeren.
alter table public.recipes drop constraint if exists recipes_yield_scope_check;
alter table public.recipes add constraint recipes_yield_scope_check
  check (yield_scope in ('all','nonveg','veg','preg','nonpreg','std','vp'));

-- Ingrediënten per recept. qty is de hoeveelheid PER PERSOON in die groep; null = naar smaak.
create table if not exists public.recipe_ingredients (
  id            uuid primary key default gen_random_uuid(),
  recipe_id     uuid not null references public.recipes(id) on delete cascade,
  ingredient_id uuid not null references public.ingredients(id) on delete restrict,
  position      int  not null default 0,
  label         text,                 -- naam in dit recept als die afwijkt, bijv. "Eidooiers" bij ingrediënt "Eieren"
  qty           numeric check (qty is null or qty >= 0),
  unit          text not null default '' check (unit in ('','g','ml','pc','bunch','clove','leaf','bulb')),
  scope         text not null default 'all' check (scope in ('all','nonveg','veg','preg','nonpreg','std','vp')),
  optional      boolean not null default false
);
create index if not exists recipe_ingredients_recipe_idx on public.recipe_ingredients (recipe_id, position);
create index if not exists recipe_ingredients_ingredient_idx on public.recipe_ingredients (ingredient_id);

-- Wanneer je wat doet, ten opzichte van de dag van het diner (D0).
create table if not exists public.recipe_plan (
  id        uuid primary key default gen_random_uuid(),
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  position  int  not null default 0,
  day       text not null check (day in ('D-5','D-4','D-3','D-2','D-1','D0-morning','D0-afternoon','D0-service')),
  task      text not null
);
create index if not exists recipe_plan_recipe_idx on public.recipe_plan (recipe_id, position);

-- ---------- draaiboeken ----------
create table if not exists public.events (
  id            uuid primary key default gen_random_uuid(),
  slug          text not null unique,
  title         text not null,
  dinner_date   date,
  guests        int  not null default 20 check (guests between 1 and 60),
  vegetarians   int  not null default 0  check (vegetarians >= 0),
  pregnant      int  not null default 0  check (pregnant >= 0),
  wine_drinkers int  check (wine_drinkers is null or wine_drinkers >= 0), -- null = gasten min zwangeren
  details       jsonb not null default '{}',  -- teksten, keukenspullen, ovenplanning
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table if not exists public.event_courses (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.events(id) on delete cascade,
  position    int  not null,              -- gangnummer
  title       text not null,
  description text not null default '',
  portion     text not null default '',
  weight      jsonb,                      -- {std, veg, vp, parts}: gram per bord
  wine        jsonb,                      -- {name, why, alt[], na, ml}
  parked      boolean not null default false, -- tijdelijk niet in menu, planning en boodschappen
  placeholder jsonb,                      -- wat er in plaats daarvan op het menu staat
  unique (event_id, position)
);

create table if not exists public.course_recipes (
  course_id uuid not null references public.event_courses(id) on delete cascade,
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  position  int  not null default 0,
  primary key (course_id, recipe_id)
);
create index if not exists course_recipes_recipe_idx on public.course_recipes (recipe_id);

-- Afgevinkte boodschappen en planningstaken, gedeeld tussen al je apparaten.
-- item_key is 'ing:<recipe_ingredients.id>' of 'plan:<recipe_plan.id>'.
create table if not exists public.event_checks (
  event_id   uuid not null references public.events(id) on delete cascade,
  item_key   text not null,
  checked_at timestamptz not null default now(),
  primary key (event_id, item_key)
);
alter table public.event_checks replica identity full;

-- ---------- toegang: alleen ingelogde gebruikers ----------
do $$
declare t text;
begin
  foreach t in array array['ingredients','recipe_ingredients','recipe_plan','events','event_courses','course_recipes','event_checks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "ingelogd" on public.%I', t);
    execute format('create policy "ingelogd" on public.%I for all to authenticated using (true) with check (true)', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------- live bijwerken tussen telefoon en computer ----------
do $$
declare t text;
begin
  foreach t in array array['events','event_checks','event_courses','recipe_ingredients','recipe_plan','ingredients'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ZatteSchoep Kookboek: tabellen voor recepten en boodschappen.
-- Plak dit in Supabase > SQL Editor > New query en klik op Run.

create table if not exists public.recipes (
  id          uuid primary key default gen_random_uuid(),
  title       text not null,
  servings    int,
  minutes     int,
  tags        text[] not null default '{}',
  ingredients text[] not null default '{}',
  steps       text[] not null default '{}',
  notes       text not null default '',
  source      text not null default '',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table if not exists public.groceries (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  done       boolean not null default false,
  recipe     text,
  created_at timestamptz not null default now()
);

-- Alleen ingelogde gebruikers mogen lezen en schrijven.
-- projecten.sql scherpt dit daarna aan: boodschappen per gebruiker, projecten alleen voor leden.
alter table public.recipes   enable row level security;
alter table public.groceries enable row level security;

drop policy if exists "ingelogd" on public.recipes;
drop policy if exists "ingelogd" on public.groceries;
create policy "ingelogd" on public.recipes   for all to authenticated using (true) with check (true);
create policy "ingelogd" on public.groceries for all to authenticated using (true) with check (true);

-- Nieuwere Supabase-projecten geven tabellen standaard geen rechten; ingelogde gebruikers krijgen ze hier.
grant select, insert, update, delete on public.recipes, public.groceries to authenticated;

-- Live bijwerken tussen telefoon en computer.
alter publication supabase_realtime add table public.recipes, public.groceries;

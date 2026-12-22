-- ZatteSchoep Kookboek: je voorraadkast (wat je al in huis hebt).
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- Wie mag wat: je voorraadkast is alleen van jou, net als je eigen boodschappenlijst.
-- Met de knop "Verreken met voorraad" streept de app af wat je genoeg in huis hebt.
-- Op je eigen lijst krijgt zo'n boodschap in_stock = true, zodat je ziet dat hij uit de voorraad komt
-- en niet in je mandje ligt. In een project wordt het gewoon afgevinkt (voor alle leden).

create table if not exists public.pantry (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name       text not null check (length(btrim(name)) > 0),
  qty        numeric check (qty is null or qty >= 0),  -- leeg = genoeg, hoeveel maakt niet uit (zout, olie)
  unit       text not null default '',                 -- zelfde eenheden als recipe_ingredients: g, ml, pc, el, tl, blik, ...
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists pantry_user_idx on public.pantry (user_id, name);

alter table public.pantry enable row level security;
drop policy if exists "eigen voorraad" on public.pantry;
create policy "eigen voorraad" on public.pantry for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant select, insert, update, delete on public.pantry to authenticated;

-- Boodschappen die je niet hoeft te kopen omdat ze in je voorraadkast staan.
alter table public.groceries add column if not exists in_stock boolean not null default false;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'pantry') then
    alter publication supabase_realtime add table public.pantry;
  end if;
end $$;

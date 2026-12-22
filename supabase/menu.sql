-- ZatteSchoep Kookboek: je eigen menu's (kleine privé-projecten voor een etentje thuis).
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- Wie mag wat: je menu's zijn alleen van jou, net als je boodschappenlijst en je voorraadkast.
-- menus      : je menu's, met een naam (bijv. "Zaterdag met Sanne")
-- menu_items : per menu welke recepten, voor hoeveel personen, de volgorde en of het al klaar is

create table if not exists public.menus (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title      text not null default 'Mijn menu' check (length(btrim(title)) > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists menus_user_idx on public.menus (user_id, created_at);

alter table public.menus enable row level security;
drop policy if exists "eigen menu's" on public.menus;
create policy "eigen menu's" on public.menus for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant select, insert, update, delete on public.menus to authenticated;

create table if not exists public.menu_items (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  recipe_id  uuid not null references public.recipes(id) on delete cascade,
  servings   int  not null default 2 check (servings between 1 and 500),
  position   int  not null default 0,
  done       boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.menu_items add column if not exists menu_id uuid references public.menus(id) on delete cascade;

-- Gerechten van vóór er meerdere menu's waren: in een eerste menu per gebruiker.
insert into public.menus (user_id, title)
select distinct mi.user_id, 'Mijn menu' from public.menu_items mi
where mi.menu_id is null and not exists (select 1 from public.menus m where m.user_id = mi.user_id);
update public.menu_items mi set menu_id = (select m.id from public.menus m where m.user_id = mi.user_id order by m.created_at limit 1)
where mi.menu_id is null;
alter table public.menu_items alter column menu_id set not null;

-- Een recept staat maar één keer op hetzelfde menu (wel op meerdere menu's).
alter table public.menu_items drop constraint if exists menu_items_user_id_recipe_id_key;
alter table public.menu_items drop constraint if exists menu_items_menu_recipe_key;
alter table public.menu_items add constraint menu_items_menu_recipe_key unique (menu_id, recipe_id);
drop index if exists public.menu_items_user_idx;
create index if not exists menu_items_menu_idx on public.menu_items (menu_id, position);

alter table public.menu_items enable row level security;
drop policy if exists "eigen menu" on public.menu_items;
create policy "eigen menu" on public.menu_items for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid())
    and exists (select 1 from public.menus m where m.id = menu_id and m.user_id = (select auth.uid())));
grant select, insert, update, delete on public.menu_items to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'menu_items') then
    alter publication supabase_realtime add table public.menu_items;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'menus') then
    alter publication supabase_realtime add table public.menus;
  end if;
end $$;

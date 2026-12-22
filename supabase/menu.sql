-- ZatteSchoep Kookboek: je eigen menu (een klein privé-project voor een etentje thuis).
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- Wie mag wat: je menu is alleen van jou, net als je boodschappenlijst en je voorraadkast.
-- Per gerecht: welk recept, voor hoeveel personen, de volgorde, en of het al klaar is.

create table if not exists public.menu_items (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  recipe_id  uuid not null references public.recipes(id) on delete cascade,
  servings   int  not null default 2 check (servings between 1 and 500),
  position   int  not null default 0,
  done       boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_id, recipe_id)
);
create index if not exists menu_items_user_idx on public.menu_items (user_id, position);

alter table public.menu_items enable row level security;
drop policy if exists "eigen menu" on public.menu_items;
create policy "eigen menu" on public.menu_items for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant select, insert, update, delete on public.menu_items to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'menu_items') then
    alter publication supabase_realtime add table public.menu_items;
  end if;
end $$;

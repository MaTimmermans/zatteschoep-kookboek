-- ZatteSchoep Kookboek: de planning van een project aanpassen.
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- De taken uit de recepten (recipe_plan) blijven van het recept. Per project kun je:
--   event_plan_moves : een recepttaak naar een andere dag of plek schuiven (alleen in dit project)
--   event_tasks      : eigen taken toevoegen, bijv. "Tafel dekken" of "Stoelen lenen". Met recipe_id hoort de taak bij een gerecht
--                      (alleen in de planning van dit project; het recept zelf verandert niet). Leeg = een losse eigen taak.
--   event_plan_days  : lege dagen toevoegen, ook eerder dan 5 dagen vooraf of na het diner
-- Een dag is een code: D-1 tot D-60 (dagen vooraf), D0-morning, D0-afternoon, D0-service (de dag zelf), D+1 tot D+30 (erna).
-- position is de volgorde binnen een dag. Taken zonder plek (nog nooit verschoven) komen na de rest, in de volgorde van het menu.
-- Wie: alle leden van het project.

create or replace function public.is_plan_day(p_day text) returns boolean
language sql immutable set search_path = public as $$
  select coalesce(p_day ~ '^(D-([1-9]|[1-5][0-9]|60)|D0-(morning|afternoon|service)|D\+([1-9]|[12][0-9]|30))$', false);
$$;

create table if not exists public.event_tasks (
  id         uuid primary key default gen_random_uuid(),
  event_id   uuid not null references public.events(id) on delete cascade,
  day        text not null check (public.is_plan_day(day)),
  position   int  not null default 0,
  task       text not null check (length(btrim(task)) between 1 and 300),
  created_by uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists event_tasks_event_idx on public.event_tasks (event_id);
alter table public.event_tasks add column if not exists recipe_id uuid references public.recipes(id) on delete set null;
create index if not exists event_tasks_recipe_idx on public.event_tasks (recipe_id);

create table if not exists public.event_plan_moves (
  event_id uuid not null references public.events(id) on delete cascade,
  plan_id  uuid not null references public.recipe_plan(id) on delete cascade,
  day      text not null check (public.is_plan_day(day)),
  position int  not null default 0,
  primary key (event_id, plan_id)
);
create index if not exists event_plan_moves_plan_idx on public.event_plan_moves (plan_id);
alter table public.event_plan_moves replica identity full;

create table if not exists public.event_plan_days (
  event_id uuid not null references public.events(id) on delete cascade,
  day      text not null check (public.is_plan_day(day)),
  primary key (event_id, day)
);
alter table public.event_plan_days replica identity full;

alter table public.event_tasks enable row level security;
alter table public.event_plan_moves enable row level security;
alter table public.event_plan_days enable row level security;
do $$
declare t text;
begin
  foreach t in array array['event_tasks','event_plan_moves','event_plan_days'] loop
    execute format('drop policy if exists "leden" on public.%I', t);
    execute format('create policy "leden" on public.%I for all to authenticated using (public.is_member(event_id)) with check (public.is_member(event_id))', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

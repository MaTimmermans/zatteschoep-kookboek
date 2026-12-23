-- ZatteSchoep Kookboek: kosten per project, verdeeld over de gasten.
-- Voer dit uit NA gasten.sql. Je kunt het veilig opnieuw draaien.
--
-- Een uitgave heeft een betaler (een gast op de gastenlijst) en wordt verdeeld over alle gasten,
-- of alleen over de gasten met één label (bijv. de wijn over wie Drinkt heeft).
-- Gasten met een label waarbij "betaalt niet mee" (exempt) aan staat, betalen nergens aan mee, bijv. de koks.
-- Het saldo per gast (betaald min aandeel) rekent de pagina uit; afrekenen doe je in een eigen app.
-- Wie: alle leden van het project mogen kosten invoeren, wijzigen en verwijderen.

alter table public.project_labels add column if not exists exempt boolean not null default false;

create table if not exists public.project_expenses (
  id           uuid primary key default gen_random_uuid(),
  event_id     uuid not null references public.events(id) on delete cascade,
  description  text not null check (length(btrim(description)) between 1 and 120),
  amount_cents int  not null check (amount_cents > 0 and amount_cents <= 10000000),   -- in centen, tot € 100.000
  paid_by      uuid not null,   -- een gast die kosten betaalde, kun je niet verwijderen (zie hieronder)
  split_label  uuid references public.project_labels(id) on delete set null,          -- null = iedereen
  spent_on     date,
  created_by   uuid default auth.uid() references auth.users(id) on delete set null,
  created_at   timestamptz not null default now()
);
-- no action in plaats van restrict: pas aan het eind gecontroleerd, zodat een heel project verwijderen altijd lukt.
alter table public.project_expenses drop constraint if exists project_expenses_paid_by_fkey;
alter table public.project_expenses add constraint project_expenses_paid_by_fkey
  foreign key (paid_by) references public.project_guests(id) on delete no action;
create index if not exists project_expenses_event_idx on public.project_expenses (event_id);
create index if not exists project_expenses_paid_by_idx on public.project_expenses (paid_by);
create index if not exists project_expenses_split_label_idx on public.project_expenses (split_label);

alter table public.project_expenses enable row level security;
-- Betaler en verdeellabel moeten bij hetzelfde project horen.
drop policy if exists "leden" on public.project_expenses;
create policy "leden" on public.project_expenses for all to authenticated
  using (public.is_member(event_id))
  with check (public.is_member(event_id)
    and public.guest_event(paid_by) = event_id
    and (split_label is null or public.label_event(split_label) = event_id));
grant select, insert, update, delete on public.project_expenses to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'project_expenses') then
    alter publication supabase_realtime add table public.project_expenses;
  end if;
end $$;

-- ZatteSchoep Kookboek: een gastenlijst per project, met labels die je zelf instelt.
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- Labels maak je per project zelf aan, bijvoorbeeld Vegetarisch, Zwanger, Drinkt of Notenallergie.
-- Een gast kan meerdere labels hebben. Een label kan meetellen voor de recepten (role):
--   veg    = eet vegetarisch   (de vegetarische regels en porties in de recepten)
--   preg   = zwanger           (de regels en porties voor zwangere gasten)
--   drinks = drinkt wijn       (het aantal wijnflessen)
-- Elke betekenis hangt aan hooguit één label per project. Labels zonder betekenis zijn alleen informatie.
--
-- Staan er gasten op de lijst, dan volgen de aantallen in events (guests, vegetarians, pregnant,
-- wine_drinkers) vanzelf uit de lijst. Is de lijst leeg, dan vul je de aantallen zelf in, zoals altijd.
-- Wie: alleen de leden van het project. Gasten zelf hebben geen account.

-- Met een gastenlijst kunnen er meer dan 60 gasten zijn.
alter table public.events drop constraint if exists events_guests_check;
alter table public.events add constraint events_guests_check check (guests between 1 and 200);

-- =====================================================================
-- 1. Tabellen
-- =====================================================================
create table if not exists public.project_labels (
  id         uuid primary key default gen_random_uuid(),
  event_id   uuid not null references public.events(id) on delete cascade,
  name       text not null check (length(btrim(name)) between 1 and 40),
  color      text not null default 'grijs',
  role       text check (role in ('veg','preg','drinks')),   -- null = telt niet mee voor de recepten
  position   int  not null default 0,
  created_at timestamptz not null default now()
);
create unique index if not exists project_labels_name_key on public.project_labels (event_id, lower(name));
create unique index if not exists project_labels_role_key on public.project_labels (event_id, role) where role is not null;

create table if not exists public.project_guests (
  id         uuid primary key default gen_random_uuid(),
  event_id   uuid not null references public.events(id) on delete cascade,
  name       text not null check (length(btrim(name)) between 1 and 80),
  note       text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists project_guests_event_idx on public.project_guests (event_id);

create table if not exists public.project_guest_labels (
  guest_id uuid not null references public.project_guests(id) on delete cascade,
  label_id uuid not null references public.project_labels(id) on delete cascade,
  primary key (guest_id, label_id)
);
create index if not exists project_guest_labels_label_idx on public.project_guest_labels (label_id);
alter table public.project_guest_labels replica identity full;

-- =====================================================================
-- 2. Toegang: alleen leden van het project
-- =====================================================================
create or replace function public.guest_event(p_guest uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select event_id from public.project_guests where id = p_guest;
$$;
create or replace function public.label_event(p_label uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select event_id from public.project_labels where id = p_label;
$$;
revoke execute on function public.guest_event(uuid), public.label_event(uuid) from public, anon;
grant execute on function public.guest_event(uuid), public.label_event(uuid) to authenticated;

alter table public.project_labels enable row level security;
alter table public.project_guests enable row level security;
alter table public.project_guest_labels enable row level security;

drop policy if exists "leden" on public.project_labels;
create policy "leden" on public.project_labels for all to authenticated
  using (public.is_member(event_id)) with check (public.is_member(event_id));

drop policy if exists "leden" on public.project_guests;
create policy "leden" on public.project_guests for all to authenticated
  using (public.is_member(event_id)) with check (public.is_member(event_id));

-- Gast en label moeten bij hetzelfde project horen.
drop policy if exists "leden" on public.project_guest_labels;
create policy "leden" on public.project_guest_labels for all to authenticated
  using (public.is_member(public.guest_event(guest_id)))
  with check (public.is_member(public.guest_event(guest_id)) and public.guest_event(guest_id) = public.label_event(label_id));

grant select, insert, update, delete on public.project_labels, public.project_guests, public.project_guest_labels to authenticated;

-- =====================================================================
-- 3. Aantallen in events gelijk houden met de lijst
-- =====================================================================
-- Andere pagina's (de projectenlijst in het kookboek) lezen events.guests. Een lege lijst verandert niets:
-- dan blijven de laatst bekende aantallen staan en vul je ze weer zelf in.
create or replace function public.sync_guest_counts(p_event uuid) returns void
language plpgsql security definer set search_path = public as $$
declare n int; v int; p int; w int; has_drinks boolean;
begin
  if p_event is null then return; end if;
  select count(*) into n from public.project_guests where event_id = p_event;
  if n = 0 then return; end if;
  select count(distinct gl.guest_id) filter (where l.role = 'veg'),
         count(distinct gl.guest_id) filter (where l.role = 'preg'),
         count(distinct gl.guest_id) filter (where l.role = 'drinks')
    into v, p, w
    from public.project_guest_labels gl join public.project_labels l on l.id = gl.label_id
   where l.event_id = p_event;
  select exists (select 1 from public.project_labels where event_id = p_event and role = 'drinks') into has_drinks;
  update public.events
     set guests = least(n, 200), vegetarians = v, pregnant = p,
         wine_drinkers = case when has_drinks then w end, updated_at = now()
   where id = p_event
     and (guests, vegetarians, pregnant, wine_drinkers) is distinct from
         (least(n, 200), v, p, case when has_drinks then w end);
end $$;

create or replace function public.guests_changed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'project_guest_labels' then
    -- Bij het weghalen van een gast of label is één van beide al weg: probeer de ander.
    perform public.sync_guest_counts(coalesce(
      public.guest_event(coalesce(new.guest_id, old.guest_id)),
      public.label_event(coalesce(new.label_id, old.label_id))));
  else
    perform public.sync_guest_counts(coalesce(new.event_id, old.event_id));
    if tg_op = 'UPDATE' and new.event_id is distinct from old.event_id then
      perform public.sync_guest_counts(old.event_id);
    end if;
  end if;
  return null;
end $$;

drop trigger if exists guests_changed on public.project_guests;
create trigger guests_changed after insert or update or delete on public.project_guests
  for each row execute function public.guests_changed();
drop trigger if exists guests_changed on public.project_labels;
create trigger guests_changed after insert or update of role, event_id or delete on public.project_labels
  for each row execute function public.guests_changed();
drop trigger if exists guests_changed on public.project_guest_labels;
create trigger guests_changed after insert or update or delete on public.project_guest_labels
  for each row execute function public.guests_changed();

-- Alleen intern te gebruiken, niet via de API.
revoke execute on function public.sync_guest_counts(uuid), public.guests_changed() from public, anon, authenticated;

-- =====================================================================
-- 4. Live bijwerken
-- =====================================================================
do $$
declare t text;
begin
  foreach t in array array['project_labels','project_guests','project_guest_labels'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

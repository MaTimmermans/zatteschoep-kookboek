-- ZatteSchoep Kookboek: alleen op uitnodiging een account maken.
-- Voer dit uit NA projecten.sql. Je kunt het veilig opnieuw draaien.
--
-- Hoe het werkt:
--   1a. In het kookboek maakt invite_link() een uitnodiging zonder e-mailadres: een geheime link die je zelf
--       doorstuurt (WhatsApp, mail, ...). Wie de link opent, kiest zelf een gebruikersnaam (naam@zatteschoep.invalid).
--   1b. Bij Delen van een project nodig je iemand uit op gebruikersnaam met invite(). Bestaat die al,
--       dan wordt diegene meteen lid van het project. Zo niet, dan krijg je een link voor precies die naam.
--   Nieuwe mensen uitnodigen (1a, en 1b zonder bestaand account) mag alleen een beheerder, tenzij een beheerder
--   dat in de app heeft vrijgegeven voor iedereen (zie Beheer hieronder).
--   2. Wie de link opent, kiest een wachtwoord. De Edge Function accept-invite maakt dan het account
--      (voor het uitgenodigde adres, of het adres dat diegene zelf invulde) en zet diegene eventueel in het project.
--   3. In Supabase staat "Allow new users to sign up" UIT, zodat er geen andere weg is om een account te maken.

create table if not exists public.invitations (
  id          uuid primary key default gen_random_uuid(),
  token       text not null unique default (replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '')),
  email       text,          -- leeg: de uitgenodigde vult het zelf in (wordt bij accepteren ingevuld)
  note        text,          -- optioneel: voor wie de link is, alleen zichtbaar voor wie uitnodigde
  event_id    uuid references public.events(id) on delete cascade,  -- optioneel: meteen lid van dit project
  invited_by  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default now() + interval '14 days',
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id) on delete set null
);
alter table public.invitations alter column email drop not null;
alter table public.invitations add column if not exists note text;
create index if not exists invitations_by_idx on public.invitations (invited_by) where accepted_at is null;

alter table public.invitations enable row level security;
drop policy if exists "eigen uitnodigingen" on public.invitations;
drop policy if exists "eigen uitnodiging intrekken" on public.invitations;
-- Je ziet alleen de uitnodigingen die je zelf hebt verstuurd, en kunt alleen die intrekken. Aanmaken gaat via invite().
create policy "eigen uitnodigingen" on public.invitations for select to authenticated using (invited_by = (select auth.uid()));
create policy "eigen uitnodiging intrekken" on public.invitations for delete to authenticated
  using (invited_by = (select auth.uid()) and accepted_at is null);
revoke all on public.invitations from anon, authenticated;
grant select, delete on public.invitations to authenticated;

-- Beheer: wie mag nieuwe mensen uitnodigen?
-- Standaard alleen beheerders. Een beheerder kan in de app (Instellingen > Beheer) uitnodigen vrijgeven voor iedereen.
-- Bestaande accounts aan een project toevoegen (Delen) kan elk lid van dat project altijd.
create table if not exists public.beheerders (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.beheerders enable row level security;
revoke all on public.beheerders from anon, authenticated;
-- De eerste keer: het oudste account wordt beheerder. Meer beheerders: insert into public.beheerders (user_id) values ('<id>');
insert into public.beheerders (user_id)
  select id from auth.users where not exists (select 1 from public.beheerders) order by created_at limit 1;

create table if not exists public.app_instellingen (
  id                      int primary key default 1 check (id = 1),
  iedereen_mag_uitnodigen boolean not null default false
);
alter table public.app_instellingen add column if not exists iedereen_mag_recepten_bewerken boolean not null default false;  -- zie recepten-rechten.sql
insert into public.app_instellingen (id) values (1) on conflict do nothing;
alter table public.app_instellingen enable row level security;
revoke all on public.app_instellingen from anon, authenticated;

create or replace function public.is_beheerder() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.beheerders where user_id = auth.uid());
$$;

create or replace function public.mag_uitnodigen() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (public.is_beheerder()
    or coalesce((select iedereen_mag_uitnodigen from public.app_instellingen where id = 1), false));
$$;

-- Wat de app moet weten: ben ik beheerder, mag ik uitnodigen, en wie zijn de beheerders (namen, om naar te verwijzen).
create or replace function public.mijn_rechten() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'beheerder', public.is_beheerder(),
    'mag_uitnodigen', public.mag_uitnodigen(),
    'iedereen_mag_uitnodigen', coalesce((select iedereen_mag_uitnodigen from public.app_instellingen where id = 1), false),
    'iedereen_mag_recepten_bewerken', coalesce((select iedereen_mag_recepten_bewerken from public.app_instellingen where id = 1), false),
    'beheerders', coalesce((select jsonb_agg(coalesce(nullif(u.raw_user_meta_data->>'naam', ''), split_part(u.email, '@', 1)) order by b.created_at)
                            from public.beheerders b join auth.users u on u.id = b.user_id), '[]'::jsonb))
  where auth.uid() is not null;
$$;

create or replace function public.zet_iedereen_mag_uitnodigen(p_aan boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_beheerder() then raise exception 'Alleen een beheerder kan dit aanpassen.'; end if;
  update public.app_instellingen set iedereen_mag_uitnodigen = coalesce(p_aan, false) where id = 1;
  return public.mijn_rechten();
end $$;

revoke execute on function public.is_beheerder(), public.mag_uitnodigen(), public.mijn_rechten(), public.zet_iedereen_mag_uitnodigen(boolean) from public, anon;
grant execute on function public.is_beheerder(), public.mag_uitnodigen(), public.mijn_rechten(), public.zet_iedereen_mag_uitnodigen(boolean) to authenticated;

-- Iemand uitnodigen, eventueel voor een project.
-- Geeft {status: 'added'} (had al een account, is nu lid), {status: 'exists'} (had al een account, geen project gekozen)
-- of {status: 'invited', token, expires_at} (stuur de link door).
create or replace function public.invite(p_email text, p_event uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_email text := lower(btrim(coalesce(p_email, ''))); v_user uuid; v_inv public.invitations;
begin
  if auth.uid() is null then raise exception 'Log eerst in.'; end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Dit is geen geldig e-mailadres.'; end if;
  if p_event is not null and not public.is_member(p_event) then raise exception 'Je bent geen lid van dit project.'; end if;

  select id into v_user from auth.users where lower(email) = v_email limit 1;
  if v_user is not null then
    if p_event is null then return jsonb_build_object('status', 'exists'); end if;
    insert into public.project_members (event_id, user_id, role) values (p_event, v_user, 'member') on conflict do nothing;
    return jsonb_build_object('status', 'added');
  end if;

  -- Nog geen account: een nieuwe uitnodiging. Dat mag alleen wie mag uitnodigen (zie Beheer hierboven).
  if not public.mag_uitnodigen() then
    raise exception 'Er is nog geen account voor %. Nieuwe mensen uitnodigen kan alleen een beheerder.',
      case when v_email like '%@zatteschoep.invalid' then split_part(v_email, '@', 1) else v_email end;
  end if;

  -- Een open uitnodiging van jou voor hetzelfde adres en project opnieuw gebruiken (met verse termijn).
  update public.invitations set expires_at = now() + interval '14 days'
  where id = (select id from public.invitations
              where lower(email) = v_email and event_id is not distinct from p_event and invited_by = auth.uid() and accepted_at is null
              order by created_at desc limit 1)
  returning * into v_inv;
  if v_inv.id is null then
    insert into public.invitations (email, event_id, invited_by) values (v_email, p_event, auth.uid()) returning * into v_inv;
  end if;
  return jsonb_build_object('status', 'invited', 'token', v_inv.token, 'expires_at', v_inv.expires_at);
end $$;

-- Een uitnodigingslink zonder e-mailadres, voor het kookboek zelf. Elke link werkt één keer.
-- Geeft {status: 'invited', token, expires_at}.
create or replace function public.invite_link(p_note text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_note text := nullif(left(btrim(coalesce(p_note, '')), 80), ''); v_inv public.invitations;
begin
  if auth.uid() is null then raise exception 'Log eerst in.'; end if;
  if not public.mag_uitnodigen() then raise exception 'Nieuwe mensen uitnodigen kan alleen een beheerder.'; end if;
  insert into public.invitations (email, note, invited_by) values (null, v_note, auth.uid()) returning * into v_inv;
  return jsonb_build_object('status', 'invited', 'token', v_inv.token, 'expires_at', v_inv.expires_at);
end $$;

-- Wat de uitnodigingspagina laat zien, voor wie nog niet is ingelogd. Zonder de geheime token zie je niets.
-- email is leeg bij een link zonder e-mailadres: dan vult de uitgenodigde het zelf in.
create or replace function public.invitation_info(p_token text)
returns table (email text, invited_by text, project_title text, project_slug text, valid boolean)
language sql stable security definer set search_path = public as $$
  select i.email, coalesce(nullif(u.raw_user_meta_data->>'naam', ''), u.email)::text, e.title, e.slug, (i.accepted_at is null and i.expires_at > now())
  from public.invitations i
  left join auth.users u on u.id = i.invited_by
  left join public.events e on e.id = i.event_id
  where i.token = p_token;
$$;

revoke execute on function public.invite(text, uuid), public.invite_link(text), public.invitation_info(text) from public;
grant execute on function public.invite(text, uuid), public.invite_link(text) to authenticated;
grant execute on function public.invitation_info(text) to anon, authenticated;

-- De Edge Function accept-invite werkt met de service-sleutel. Nieuwere projecten geven die rol niet vanzelf rechten op nieuwe tabellen.
grant select, update on public.invitations to service_role;  -- update: accepted_at, accepted_by en email
grant select on public.events to service_role;
grant select, insert on public.project_members to service_role;

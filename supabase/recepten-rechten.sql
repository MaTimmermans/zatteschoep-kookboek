-- ZatteSchoep Kookboek: wie mag een recept bewerken of verwijderen?
-- Voer dit uit NA uitnodigingen.sql (daar staan de beheerders en app_instellingen). Je kunt het veilig opnieuw draaien.
--
-- Iedereen die is ingelogd kan alle recepten lezen en nieuwe recepten maken.
-- Bewerken en verwijderen kan alleen wie het recept maakte, of een beheerder.
-- Een beheerder kan in de app (Instellingen > Beheer) bewerken vrijgeven voor iedereen.
-- Dat geldt ook voor de gestructureerde regels van een recept (recipe_ingredients, recipe_plan).

alter table public.app_instellingen add column if not exists iedereen_mag_recepten_bewerken boolean not null default false;

-- Wie het recept maakte. Recepten van vóór deze regel komen op naam van de eerste beheerder.
alter table public.recipes add column if not exists created_by uuid references auth.users(id) on delete set null;
alter table public.recipes alter column created_by set default auth.uid();
update public.recipes set created_by = (select user_id from public.beheerders order by created_at limit 1)
  where created_by is null;
create index if not exists recipes_created_by_idx on public.recipes (created_by);

create or replace function public.mag_recept_bewerken(p_maker uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (p_maker = auth.uid() or public.is_beheerder()
    or coalesce((select iedereen_mag_recepten_bewerken from public.app_instellingen where id = 1), false));
$$;

create or replace function public.mag_recept_id_bewerken(p_recipe uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select public.mag_recept_bewerken(created_by) from public.recipes where id = p_recipe), false);
$$;

create or replace function public.zet_iedereen_mag_recepten_bewerken(p_aan boolean) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_beheerder() then raise exception 'Alleen een beheerder kan dit aanpassen.'; end if;
  update public.app_instellingen set iedereen_mag_recepten_bewerken = coalesce(p_aan, false) where id = 1;
  return public.mijn_rechten();
end $$;

revoke execute on function public.mag_recept_bewerken(uuid), public.mag_recept_id_bewerken(uuid),
  public.zet_iedereen_mag_recepten_bewerken(boolean) from public, anon;
grant execute on function public.mag_recept_bewerken(uuid), public.mag_recept_id_bewerken(uuid),
  public.zet_iedereen_mag_recepten_bewerken(boolean) to authenticated;

-- De maker blijft de maker: alleen een beheerder (of de SQL Editor) kan hem veranderen.
create or replace function public.recipes_maker_vast() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.created_by is distinct from old.created_by and auth.uid() is not null and not public.is_beheerder() then
    new.created_by := old.created_by;
  end if;
  return new;
end $$;
drop trigger if exists recipes_maker_vast on public.recipes;
create trigger recipes_maker_vast before update on public.recipes for each row execute function public.recipes_maker_vast();

-- Recepten
drop policy if exists "ingelogd" on public.recipes;
drop policy if exists "iedereen leest recepten" on public.recipes;
drop policy if exists "nieuw recept" on public.recipes;
drop policy if exists "maker of beheerder wijzigt" on public.recipes;
drop policy if exists "maker of beheerder verwijdert" on public.recipes;
create policy "iedereen leest recepten" on public.recipes for select to authenticated using (true);
create policy "nieuw recept" on public.recipes for insert to authenticated with check (created_by = (select auth.uid()));
create policy "maker of beheerder wijzigt" on public.recipes for update to authenticated
  using (public.mag_recept_bewerken(created_by)) with check (public.mag_recept_bewerken(created_by));
create policy "maker of beheerder verwijdert" on public.recipes for delete to authenticated
  using (public.mag_recept_bewerken(created_by));

-- De regels van een recept volgen het recept.
do $$
declare t text;
begin
  foreach t in array array['recipe_ingredients','recipe_plan'] loop
    execute format('drop policy if exists "ingelogd" on public.%I', t);
    execute format('drop policy if exists "iedereen leest" on public.%I', t);
    execute format('drop policy if exists "wie het recept mag bewerken" on public.%I', t);
    execute format('create policy "iedereen leest" on public.%I for select to authenticated using (true)', t);
    execute format('create policy "wie het recept mag bewerken" on public.%I for all to authenticated
      using (public.mag_recept_id_bewerken(recipe_id)) with check (public.mag_recept_id_bewerken(recipe_id))', t);
  end loop;
end $$;

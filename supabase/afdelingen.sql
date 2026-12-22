-- Boodschappenlijst per winkelafdeling.
-- Elke boodschap krijgt een afdeling (category). De database vult die zelf in, ook voor boodschappen
-- die het script tools/kookboek.py toevoegt: eerst uit de tabel ingredients (zelfde naam), anders geraden
-- met guess_category() uit projecten.sql. Kies je in de app zelf een andere afdeling, dan blijft die staan.
-- Draaien na projecten.sql. Mag opnieuw.

alter table public.groceries add column if not exists category text;

create or replace function public.grocery_category(p_line text) returns text
language plpgsql stable set search_path = public as $$
declare v_name text; v_cat text;
begin
  v_name := (public.parse_ingredient_line(p_line, 1)).name;
  if v_name is not null then
    select category into v_cat from public.ingredients
      where lower(name) = lower(v_name) and category is not null and category <> 'Overig' limit 1;
  end if;
  return coalesce(v_cat, public.guess_category(coalesce(p_line, '')));
end $$;

create or replace function public.groceries_set_category() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.category is null or new.category = '' then new.category := public.grocery_category(new.name); end if;
  elsif new.name is distinct from old.name and new.category is not distinct from old.category then
    new.category := public.grocery_category(new.name);
  end if;
  return new;
end $$;

drop trigger if exists groceries_category on public.groceries;
create trigger groceries_category before insert or update on public.groceries
  for each row execute function public.groceries_set_category();

update public.groceries set category = public.grocery_category(name) where category is null;

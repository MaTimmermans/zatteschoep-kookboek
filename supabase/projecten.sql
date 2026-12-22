-- ZatteSchoep Kookboek: projecten (zoals het kerstdiner) delen tussen gebruikers,
-- een eigen boodschappenlijst per gebruiker, en ingrediënten die vanzelf met recepten meekomen.
-- Voer dit uit NA schema.sql en draaiboek.sql. Je kunt het veilig opnieuw draaien.
--
-- Wie mag wat:
--   recepten en ingrediënten  : alle ingelogde gebruikers (één gedeeld kookboek)
--   projecten, gangen, vinkjes: alleen de leden van dat project
--   boodschappen (groceries)  : alleen jijzelf

-- =====================================================================
-- 1. Eigen boodschappenlijst per gebruiker
-- =====================================================================
alter table public.groceries add column if not exists user_id uuid default auth.uid() references auth.users(id) on delete cascade;
update public.groceries set user_id = (select id from auth.users order by created_at limit 1) where user_id is null;
alter table public.groceries alter column user_id set not null;
create index if not exists groceries_user_idx on public.groceries (user_id, created_at);
drop policy if exists "ingelogd" on public.groceries;
drop policy if exists "eigen lijst" on public.groceries;
create policy "eigen lijst" on public.groceries for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- =====================================================================
-- 2. Projecten met leden
-- =====================================================================
alter table public.events add column if not exists created_by uuid default auth.uid() references auth.users(id) on delete set null;

create table if not exists public.project_members (
  event_id uuid not null references public.events(id) on delete cascade,
  user_id  uuid not null references auth.users(id) on delete cascade,
  role     text not null default 'member' check (role in ('owner','member')),
  added_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
create index if not exists project_members_user_idx on public.project_members (user_id);

-- Hulpfuncties voor de toegangsregels (security definer, zodat de regels elkaar niet in een lus aanroepen).
create or replace function public.is_member(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.project_members where event_id = p_event and user_id = auth.uid());
$$;
create or replace function public.is_owner(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.project_members where event_id = p_event and user_id = auth.uid() and role = 'owner');
$$;
create or replace function public.course_event(p_course uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select event_id from public.event_courses where id = p_course;
$$;

-- Wie een project maakt, wordt er eigenaar van.
create or replace function public.events_add_owner() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.created_by, auth.uid()) is not null then
    insert into public.project_members (event_id, user_id, role)
    values (new.id, coalesce(new.created_by, auth.uid()), 'owner') on conflict do nothing;
  end if;
  return null;
end $$;
drop trigger if exists events_add_owner on public.events;
create trigger events_add_owner after insert on public.events for each row execute function public.events_add_owner();
-- Alleen als trigger te gebruiken, niet via de API.
revoke execute on function public.events_add_owner() from public, anon, authenticated;

-- Bestaande projecten (het kerstdiner) horen bij de eerste gebruiker.
update public.events set created_by = (select id from auth.users order by created_at limit 1) where created_by is null;
insert into public.project_members (event_id, user_id, role)
select id, created_by, 'owner' from public.events where created_by is not null on conflict do nothing;

-- Toegangsregels
drop policy if exists "ingelogd" on public.events;
drop policy if exists "leden lezen" on public.events;
drop policy if exists "nieuw project" on public.events;
drop policy if exists "leden wijzigen" on public.events;
drop policy if exists "eigenaar verwijdert" on public.events;
create policy "leden lezen"         on public.events for select to authenticated using (public.is_member(id) or created_by = (select auth.uid()));
create policy "nieuw project"       on public.events for insert to authenticated with check (created_by = (select auth.uid()));
create policy "leden wijzigen"      on public.events for update to authenticated using (public.is_member(id)) with check (public.is_member(id));
create policy "eigenaar verwijdert" on public.events for delete to authenticated using (public.is_owner(id));

drop policy if exists "ingelogd" on public.event_courses;
drop policy if exists "leden" on public.event_courses;
create policy "leden" on public.event_courses for all to authenticated using (public.is_member(event_id)) with check (public.is_member(event_id));

drop policy if exists "ingelogd" on public.course_recipes;
drop policy if exists "leden" on public.course_recipes;
create policy "leden" on public.course_recipes for all to authenticated
  using (public.is_member(public.course_event(course_id))) with check (public.is_member(public.course_event(course_id)));

drop policy if exists "ingelogd" on public.event_checks;
drop policy if exists "leden" on public.event_checks;
create policy "leden" on public.event_checks for all to authenticated using (public.is_member(event_id)) with check (public.is_member(event_id));

alter table public.project_members enable row level security;
drop policy if exists "leden zien leden" on public.project_members;
drop policy if exists "weggaan of verwijderen" on public.project_members;
create policy "leden zien leden" on public.project_members for select to authenticated using (public.is_member(event_id));
-- Een lid mag zelf weggaan; de eigenaar mag anderen verwijderen. De eigenaar zelf gaat niet weg (die verwijdert het project).
create policy "weggaan of verwijderen" on public.project_members for delete to authenticated
  using ((user_id = (select auth.uid()) and role <> 'owner') or (public.is_owner(event_id) and user_id <> (select auth.uid())));
grant select, delete on public.project_members to authenticated;

-- Iemand toevoegen aan een project, op e-mailadres. Diegene moet al een account hebben.
create or replace function public.share_project(p_event uuid, p_email text) returns text
language plpgsql security definer set search_path = public as $$
declare v_user uuid;
begin
  if not public.is_member(p_event) then raise exception 'Je bent geen lid van dit project.'; end if;
  select id into v_user from auth.users where lower(email) = lower(btrim(p_email)) limit 1;
  if v_user is null then
    raise exception 'Er is nog geen account met dit e-mailadres. Laat diegene eerst een account maken in de app.';
  end if;
  insert into public.project_members (event_id, user_id, role) values (p_event, v_user, 'member') on conflict do nothing;
  return 'ok';
end $$;

-- Leden van een project (alleen voor leden van dat project). email = de naam zoals iemand die schrijft
-- (user_metadata.naam), en anders het e-mailadres.
create or replace function public.project_member_list(p_event uuid)
returns table (user_id uuid, email text, role text, is_me boolean)
language sql stable security definer set search_path = public as $$
  select m.user_id, coalesce(nullif(u.raw_user_meta_data->>'naam', ''), u.email)::text, m.role, m.user_id = auth.uid()
  from public.project_members m join auth.users u on u.id = m.user_id
  where m.event_id = p_event and public.is_member(p_event)
  order by m.role = 'owner' desc, lower(coalesce(nullif(u.raw_user_meta_data->>'naam', ''), u.email));
$$;

revoke execute on function public.share_project(uuid, text), public.project_member_list(uuid),
  public.is_member(uuid), public.is_owner(uuid), public.course_event(uuid) from public, anon;
grant execute on function public.share_project(uuid, text), public.project_member_list(uuid),
  public.is_member(uuid), public.is_owner(uuid), public.course_event(uuid) to authenticated;

-- =====================================================================
-- 3. Ingrediënten die met de recepten meekomen
-- =====================================================================
-- ingredients_source: 'text' = de regels in recipes.ingredients zijn de bron (kookboek, kookboek.py);
--                     'structured' = recipe_ingredients is de bron (draaiboekrecepten) en de tekst wordt eruit gemaakt.
alter table public.recipes add column if not exists ingredients_source text not null default 'text';
alter table public.recipes drop constraint if exists recipes_ingredients_source_check;
alter table public.recipes add constraint recipes_ingredients_source_check check (ingredients_source in ('text','structured'));
-- Eenheden uit gewone recepten (el, tl, blik, ...) mogen ook.
alter table public.recipe_ingredients drop constraint if exists recipe_ingredients_unit_check;

-- Hoeveelheid netjes opschrijven, zoals de pagina dat doet: naar boven afgerond.
create or replace function public.fmt_qty(q numeric, u text) returns text
language plpgsql immutable set search_path = public as $$
declare n numeric; names text[];
begin
  if q is null then return null; end if;
  if q <= 0 then return '–'; end if;
  if u in ('g','ml') then
    if q >= 1000 then
      return replace(trim(trailing '.' from trim(trailing '0' from (ceil(q/50)*50/1000)::numeric(12,2)::text)), '.', ',') || case u when 'g' then ' kg' else ' L' end;
    end if;
    n := case when q < 10 then ceil(q) when q < 100 then ceil(q/5)*5 else ceil(q/10)*10 end;
    return n::int || ' ' || u;
  end if;
  n := ceil(q - 1e-9);
  names := case u when 'pc' then array['',''] when 'bunch' then array['bos','bossen'] when 'clove' then array['teen','tenen']
    when 'leaf' then array['blad','blaadjes'] when 'bulb' then array['knol','knollen'] when 'blik' then array['blik','blikken']
    when 'zak' then array['zak','zakken'] when 'zakje' then array['zakje','zakjes'] when 'pak' then array['pak','pakken']
    when 'pot' then array['pot','potten'] when 'potje' then array['potje','potjes'] when 'plak' then array['plak','plakken']
    when 'takje' then array['takje','takjes'] when 'snuf' then array['snuf','snufjes'] when 'scheut' then array['scheut','scheutjes']
    when 'handje' then array['handje','handjes'] else array[u,u] end;
  return n::int || case when coalesce(names[1],'') = '' then '' else ' ' || case when n = 1 then names[1] else names[2] end end;
end $$;

-- Leesbare ingrediëntregels uit de gestructureerde regels, voor p_persons gasten die het origineel eten.
create or replace function public.recipe_text(p_recipe uuid, p_persons int) returns text[]
language sql stable set search_path = public as $$
  select coalesce(array_agg(line order by grp, position), '{}') from (
    select case when ri.scope in ('all','nonveg','std','nonpreg') then 0 when ri.scope = 'vp' then 1 when ri.scope = 'veg' then 2 else 3 end as grp,
      ri.position,
      case when ri.scope in ('all','nonveg','std','nonpreg') then ''
           when ri.scope = 'vp' then 'Per vegetarische of zwangere gast extra: '
           when ri.scope = 'veg' then 'Per vegetarische gast extra: '
           else 'Per zwangere gast: ' end
      || case when ri.qty is null then coalesce(ri.label, g.name) || ' (naar smaak)'
              else public.fmt_qty(ri.qty * case when ri.scope in ('all','nonveg','std','nonpreg') then p_persons else 1 end, ri.unit) || ' ' || coalesce(ri.label, g.name) end
      || case when ri.optional then ' (optioneel)' else '' end as line
    from public.recipe_ingredients ri join public.ingredients g on g.id = ri.ingredient_id
    where ri.recipe_id = p_recipe) x;
$$;

-- Winkelafdeling raden voor een nieuw ingrediënt uit een gewoon recept (en voor boodschappen, zie afdelingen.sql).
-- De volgorde telt: houdbaar eerst (gedroogde tijm, tomatenpuree, bonen uit blik), groente vóór fruit (aardappel bevat "appel").
create or replace function public.guess_category(p_name text) returns text
language sql immutable set search_path = public as $$
  select case
    when p_name ~* '(\mblik|gedroogd|puree|passata|poeder|bouillon|\mfond\M|olie\M|azijn|saus|ketjap|mosterd|ketchup|mayonaise|pasta\M|spaghetti|penne|macaroni|fusilli|tagliatelle|linguine|farfalle|orzo|lasagne|noedel|rijst|couscous|bulgur|bloem\M|meel\M|suiker|zout|peperkorrels|(?<!rode |groene |spaanse )\mpeper\M|kruiden\M|specerij|kaneel|piment|nootmuskaat|komijn|kerrie|curry|bakpoeder|\mgist|honing|siroop|\mjam\M|chocola|cacao|noten|amandel|hazelno|walno|pinda|pijnboompit|linzen|kikkererwt|vanille|maizena|paneermeel|olijven|kappertjes|ansjovis|pesto|chips)' then 'Voorraadkast'
    when p_name ~* '(wijn|\mport\M|bier|cognac|\mrum\M|likeur|sherry)' then 'Wijn, port & bier om mee te koken'
    when p_name ~* '(\mkip|vlees|\mgehakt|spek|\mham\M|worst|biefstuk|rund|varken|\mlam|eend|kalkoen|\mvis\M|zalm|tonijn|garnal|kabeljauw|mossel|forel|schelvis|octopus|inktvis|ossenhaas|bacon|chorizo|pancetta|salami|prosciutto|karbonade)' then 'Slager & visboer'
    when p_name ~* '(melk|room|boter|kaas|yoghurt|kwark|\mei\M|eieren|eidooier|crème fraîche|mascarpone|mozzarella|parmezaan|pecorino|kefalotiri|feta|ricotta|tzatziki|zuivel)' then 'Zuivel & eieren'
    when p_name ~* '(brood|brioche|\mbol\M|\mbollen|bolletje|pita|wrap|tortilla\M|croissant|beschuit|croutons)' then 'Bakker'
    when p_name ~* '(\mui\M|uien|uitjes|sjalot|knoflook|tomaat|tomaten|paprika|courgette|aubergine|wortel|peen|prei|selderij|spinazie|\msla\M|salade|ijsberg|rucola|komkommer|broccoli|bloemkool|\mkool|spruit|champignon|paddenstoel|aardappel|peultje|tuinbonen|peterselie|basilicum|koriander|tijm|rozemarijn|bieslook|dille|kervel|majoraan|oregano|munt|gember|venkel|biet|pompoen|sperzie|boontjes|doperwt|mais|avocado|bosui|lente-?ui|salie|laurier|chili|rode peper|groene peper)' then 'Groente & kruiden'
    when p_name ~* '(appel|\mpeer|peren|citroen|limoen|sinaasappel|banaan|framb|aardbei|bessen|druif|druiven|mango|ananas|meloen|kers|pruim|vijg)' then 'Fruit'
    else 'Overig' end;
$$;

-- Eén regel als "400 g spaghetti" uit elkaar halen. qty is per persoon (gedeeld door p_servings).
create or replace function public.parse_ingredient_line(p_line text, p_servings numeric,
  out qty numeric, out unit text, out name text, out label text)
language plpgsql immutable set search_path = public as $$
declare m text[]; n numeric; word text; f numeric; rest text; line text;
begin
  line := btrim(regexp_replace(coalesce(p_line,''), '\s+', ' ', 'g'));
  unit := '';
  m := regexp_match(line, '^(\d+[.,]\d+|\d+ ?/ ?\d+|\d+|½|¼|¾)\s*(.*)$');
  if m is null then
    qty := null; rest := line;
  else
    n := case m[1] when '½' then 0.5 when '¼' then 0.25 when '¾' then 0.75 else
           case when m[1] like '%/%' then replace(split_part(m[1],'/',1),' ','')::numeric / nullif(replace(split_part(m[1],'/',2),' ','')::numeric, 0)
                else replace(m[1], ',', '.')::numeric end end;
    rest := m[2];
    word := lower(split_part(rest, ' ', 1));
    select x.u, x.f into unit, f from (values
      ('g','g',1),('gr','g',1),('gram','g',1),('kg','g',1000),('kilo','g',1000),
      ('ml','ml',1),('cl','ml',10),('dl','ml',100),('l','ml',1000),('liter','ml',1000),
      ('el','el',1),('eetlepel','el',1),('eetlepels','el',1),('tl','tl',1),('theelepel','tl',1),('theelepels','tl',1),
      ('teen','clove',1),('teentje','clove',1),('teentjes','clove',1),('tenen','clove',1),
      ('bos','bunch',1),('bosje','bunch',1),('bossen','bunch',1),('bosjes','bunch',1),
      ('blad','leaf',1),('blaadje','leaf',1),('blaadjes','leaf',1),('knol','bulb',1),('knollen','bulb',1),
      ('stuk','pc',1),('stuks','pc',1),('st','pc',1),
      ('blik','blik',1),('blikken','blik',1),('blikje','blik',1),('blikjes','blik',1),
      ('zak','zak',1),('zakken','zak',1),('zakje','zakje',1),('zakjes','zakje',1),
      ('pak','pak',1),('pakken','pak',1),('pakje','pak',1),('pakjes','pak',1),
      ('pot','pot',1),('potten','pot',1),('potje','potje',1),('potjes','potje',1),
      ('plak','plak',1),('plakken','plak',1),('plakje','plak',1),('plakjes','plak',1),
      ('takje','takje',1),('takjes','takje',1),('snuf','snuf',1),('snufje','snuf',1),
      ('scheut','scheut',1),('scheutje','scheut',1),('handje','handje',1),('handvol','handje',1)
    ) as x(w, u, f) where x.w = word;
    if unit is null or unit = '' then unit := 'pc'; f := 1;
    else rest := btrim(substr(rest, length(split_part(rest, ' ', 1)) + 1)); end if;
    rest := regexp_replace(rest, '^(van|aan) ', '');
    qty := n * f / greatest(coalesce(p_servings, 4), 1);
  end if;
  if rest = '' then name := null; return; end if;
  rest := upper(left(rest, 1)) || substr(rest, 2);
  name := btrim(split_part(rest, ',', 1));   -- "Ui, gesnipperd" koop je als "Ui"
  label := case when rest = name then null else rest end;
end $$;

-- Gestructureerde regels opnieuw opbouwen uit de tekstregels van een gewoon recept.
-- Bestaande regels houden hun id (en dus de vinkjes in projecten) als het ingrediënt gelijk blijft.
-- Schrijf een regel als "hoeveelheid eenheid ingrediënt, toelichting": "1 ui, klein, fijngesnipperd" wordt ingrediënt Ui.
-- Een regel met ", optioneel", ", om te serveren" of ", om te garneren" is optioneel: die gaat niet vanzelf op de boodschappenlijst.
create or replace function public.sync_text_recipe(p_recipe uuid) returns void
language plpgsql set search_path = public as $$
declare r public.recipes; line text; pos int := 0; p record; v_ing uuid; v_row uuid; keep uuid[] := '{}'; v_opt boolean;
begin
  select * into r from public.recipes where id = p_recipe;
  if not found or r.ingredients_source <> 'text' then return; end if;
  foreach line in array coalesce(r.ingredients, '{}') loop
    select * into p from public.parse_ingredient_line(line, r.servings);
    continue when p.name is null;
    select id into v_ing from public.ingredients where lower(name) = lower(p.name) limit 1;
    if v_ing is null then
      insert into public.ingredients (name, category) values (p.name, public.guess_category(p.name))
      on conflict (name) do update set name = excluded.name returning id into v_ing;
    end if;
    v_opt := line ~* '[,(]\s*(optioneel|om te serveren|om te garneren)';
    select id into v_row from public.recipe_ingredients
      where recipe_id = p_recipe and ingredient_id = v_ing and not (id = any(keep)) order by position limit 1;
    if v_row is null then
      insert into public.recipe_ingredients (recipe_id, ingredient_id, position, label, qty, unit, scope, optional)
      values (p_recipe, v_ing, pos, p.label, p.qty, p.unit, 'all', v_opt) returning id into v_row;
    else
      update public.recipe_ingredients set position = pos, label = p.label, qty = p.qty, unit = p.unit, scope = 'all', optional = v_opt where id = v_row;
    end if;
    keep := keep || v_row; pos := pos + 1;
  end loop;
  delete from public.recipe_ingredients where recipe_id = p_recipe and not (id = any(keep));
end $$;

-- Triggers die tekst en structuur bij elkaar houden.
create or replace function public.recipes_before() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.ingredients_source = 'structured' then
    new.ingredients := public.recipe_text(new.id, coalesce(new.servings, 4));
  end if;
  return new;
end $$;
drop trigger if exists recipes_before on public.recipes;
create trigger recipes_before before insert or update on public.recipes for each row execute function public.recipes_before();

create or replace function public.recipes_after() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.ingredients_source = 'text' and (tg_op = 'INSERT' or new.ingredients is distinct from old.ingredients
      or new.servings is distinct from old.servings or old.ingredients_source <> 'text') then
    perform public.sync_text_recipe(new.id);
  end if;
  return null;
end $$;
drop trigger if exists recipes_after on public.recipes;
create trigger recipes_after after insert or update on public.recipes for each row execute function public.recipes_after();

create or replace function public.recipe_ingredients_changed() returns trigger
language plpgsql set search_path = public as $$
begin
  -- Bij een draaiboekrecept de tekstregels opnieuw laten maken (recipes_before doet het werk).
  update public.recipes set ingredients = ingredients
  where id = coalesce(new.recipe_id, old.recipe_id) and ingredients_source = 'structured';
  return null;
end $$;
drop trigger if exists recipe_ingredients_changed on public.recipe_ingredients;
create trigger recipe_ingredients_changed after insert or update or delete on public.recipe_ingredients
  for each row execute function public.recipe_ingredients_changed();

-- Draaiboekrecepten: structuur is de bron, gerekend voor 4 personen in het kookboek. Dit vult ook de tekstkolom.
update public.recipes set ingredients_source = 'structured', servings = coalesce(servings, 4)
where id in (select recipe_id from public.recipe_ingredients) and slug is not null;
-- Gewone recepten die al bestaan krijgen hun gestructureerde regels.
select public.sync_text_recipe(id) from public.recipes where ingredients_source = 'text';

-- =====================================================================
-- 4. Live bijwerken
-- =====================================================================
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'course_recipes') then
    alter publication supabase_realtime add table public.course_recipes;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'project_members') then
    alter publication supabase_realtime add table public.project_members;
  end if;
end $$;

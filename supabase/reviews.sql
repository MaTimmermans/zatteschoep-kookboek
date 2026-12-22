-- ZatteSchoep Kookboek: reviews van recepten, met een foto erbij als je wilt.
-- Voer dit uit NA schema.sql. Je kunt het veilig opnieuw draaien.
--
-- Wie mag wat: iedereen met een account leest alle reviews (net als de recepten);
-- je schrijft, wijzigt en verwijdert alleen je eigen review. Eén review per persoon per recept.
-- taste      : hoe lekker, 0 tot 5 sterren
-- difficulty : hoe moeilijk, 0 (heel makkelijk) tot 5 (heel moeilijk); mag leeg
-- photo_path : de foto in de opslagmap review-fotos; de app verkleint hem eerst (±1280 px) en zet er een
--              kleine versie naast met "-klein" voor ".jpg".

create table if not exists public.recipe_reviews (
  id          uuid primary key default gen_random_uuid(),
  recipe_id   uuid not null references public.recipes(id) on delete cascade,
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  author      text not null default '' check (length(author) <= 60),
  taste       smallint not null check (taste between 0 and 5),
  difficulty  smallint check (difficulty between 0 and 5),
  comment     text not null default '' check (length(comment) <= 4000),
  photo_path  text check (photo_path is null or photo_path like (user_id::text || '/%')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (recipe_id, user_id)
);
create index if not exists recipe_reviews_user_idx on public.recipe_reviews (user_id);

alter table public.recipe_reviews enable row level security;
drop policy if exists "iedereen leest reviews" on public.recipe_reviews;
drop policy if exists "eigen review schrijven" on public.recipe_reviews;
drop policy if exists "eigen review wijzigen" on public.recipe_reviews;
drop policy if exists "eigen review verwijderen" on public.recipe_reviews;
create policy "iedereen leest reviews" on public.recipe_reviews for select to authenticated using (true);
create policy "eigen review schrijven" on public.recipe_reviews for insert to authenticated with check (user_id = (select auth.uid()));
create policy "eigen review wijzigen" on public.recipe_reviews for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "eigen review verwijderen" on public.recipe_reviews for delete to authenticated using (user_id = (select auth.uid()));
grant select, insert, update, delete on public.recipe_reviews to authenticated;

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'recipe_reviews') then
    alter publication supabase_realtime add table public.recipe_reviews;
  end if;
end $$;

-- Opslagmap voor de foto's: niet openbaar, alleen voor wie is ingelogd. Max 2 MB per bestand, alleen JPEG/WebP.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('review-fotos', 'review-fotos', false, 2097152, array['image/jpeg', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- Iedereen die is ingelogd mag de foto's zien; je zet foto's alleen in je eigen map (<jouw id>/...).
drop policy if exists "review-fotos lezen" on storage.objects;
drop policy if exists "review-fotos eigen map toevoegen" on storage.objects;
drop policy if exists "review-fotos eigen map wijzigen" on storage.objects;
drop policy if exists "review-fotos eigen map verwijderen" on storage.objects;
create policy "review-fotos lezen" on storage.objects for select to authenticated
  using (bucket_id = 'review-fotos');
create policy "review-fotos eigen map toevoegen" on storage.objects for insert to authenticated
  with check (bucket_id = 'review-fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "review-fotos eigen map wijzigen" on storage.objects for update to authenticated
  using (bucket_id = 'review-fotos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'review-fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "review-fotos eigen map verwijderen" on storage.objects for delete to authenticated
  using (bucket_id = 'review-fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);

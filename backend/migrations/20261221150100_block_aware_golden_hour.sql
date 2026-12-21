-- Golden Hour posts and media are block-aware (REQ-327; VISION.md §15
-- "Blocking and shared circles": both people stay in the circle, but each
-- stops seeing the other's posts in it).
--
-- golden_hour_posts' read policy and the golden-hour bucket's read policy
-- only checked circle membership (plus post-to-see for media), so a member
-- in a block relationship with the poster still saw the row and could fetch
-- the capture. Both now also require that neither person blocked the other.
-- The poster's own rows and uploads stay readable (no one can block
-- themselves). For media, the poster is the user_id of the golden_hour_posts
-- row whose media_path is the object name; an object with no post row yet
-- is readable only by its uploader. The media policy is now scoped to
-- authenticated (anon never had a way to pass it: it needs a member).

drop policy if exists "Members read golden hour posts" on public.golden_hour_posts;
create policy "Members read golden hour posts" on public.golden_hour_posts
  for select
  using (
    is_circle_member(circle_id)
    and (user_id = public.user_id() or not is_blocked(user_id))
  );

create or replace function public.golden_hour_media_unblocked(p_name text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.golden_hour_posts g
    where g.media_path = p_name
      and not public.is_blocked(g.user_id)
  );
$function$;
revoke execute on function public.golden_hour_media_unblocked(text) from public, anon;
grant execute on function public.golden_hour_media_unblocked(text) to authenticated;

create index if not exists golden_hour_posts_media_path_idx
  on public.golden_hour_posts (media_path) where media_path is not null;

drop policy if exists "Golden hour members read media" on storage.objects;
create policy "Golden hour members read media"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'golden-hour'
    and is_circle_member(((storage.foldername(name))[1])::uuid)
    and (
      starts_with(storage.filename(name), user_id() || '-')
      or (
        has_golden_hour_post(
          ((storage.foldername(name))[1])::uuid,
          (storage.foldername(name))[2]
        )
        and golden_hour_media_unblocked(name)
      )
    )
  );

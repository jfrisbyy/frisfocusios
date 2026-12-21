-- Story rows and story media follow one visibility rule (REQ-236; VISION.md
-- §15 "Blocking and shared circles", §21 Stories):
--   general story (circle_id is null): the author's non-blocked friends;
--   circle story: non-blocked members of that circle;
--   the author always sees their own.
--
-- Two gaps closed:
-- 1. story_posts' "Read visible stories" policy (20260611074604) let every
--    circle member read a circle story even when they were in a block with
--    the author. 20260906094314 fixed can_see_story (likes, comments, views)
--    but never the table's own policy. It now has the same shape.
-- 2. The stories bucket read policy keyed off the folder owner only:
--    are_friends(author) OR shares_circle_with(author). So a friend outside
--    the circle could fetch circle-story media, and any member of any shared
--    circle who isn't a friend could fetch general-story media. Media is now
--    readable when the story_posts row that points at it is visible
--    (can_see_story), plus the uploader's own folder (which covers the
--    upload-then-insert gap and the author's own reads).
-- Suspended authors stay hidden through can_see_story and the existing
-- restrictive policy on story_posts.

drop policy if exists "Read visible stories" on public.story_posts;
create policy "Read visible stories" on public.story_posts
  for select
  using (
    author_id = public.user_id()
    or (
      not is_blocked(author_id)
      and (
        (circle_id is not null and is_circle_member(circle_id))
        or (circle_id is null and are_friends(author_id))
      )
    )
  );

create or replace function public.can_see_story_media(p_name text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.story_posts p
    where p.media_path = p_name
      and public.can_see_story(p.id)
  );
$function$;
revoke execute on function public.can_see_story_media(text) from public, anon;
grant execute on function public.can_see_story_media(text) to authenticated;

create index if not exists story_posts_media_path_idx
  on public.story_posts (media_path) where media_path is not null;

drop policy if exists "Stories read own friends or circle" on storage.objects;
create policy "Stories read own friends or circle"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'stories'
    and (
      (storage.foldername(name))[1] = user_id()
      or can_see_story_media(name)
    )
  );

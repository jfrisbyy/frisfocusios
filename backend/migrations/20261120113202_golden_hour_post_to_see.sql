-- Rationale: backend/migrations/20261120000114_golden_hour_post_to_see.sql
create or replace function public.has_golden_hour_post(p_circle_id uuid, p_day text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.golden_hour_posts g
    where g.circle_id = p_circle_id
      and g.user_id = public.user_id()
      and to_char(g.day, 'YYYY-MM-DD') = p_day
  );
$function$;
drop policy if exists "Golden hour members read media" on storage.objects;
create policy "Golden hour members read media"
  on storage.objects
  for select
  using (
    bucket_id = 'golden-hour'
    and is_circle_member(((storage.foldername(name))[1])::uuid)
    and (
      starts_with(storage.filename(name), user_id() || '-')
      or has_golden_hour_post(
        ((storage.foldername(name))[1])::uuid,
        (storage.foldername(name))[2]
      )
    )
  );
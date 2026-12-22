-- A time-boxed circle closes when its window ends (REQ-388, VISION §15).
--
-- Once a time-boxed circle's end_date has passed, nobody adds to it: new
-- check-offs, contributions and clips are refused. Everything already there
-- stays readable (Our story). The owner reopens it by moving end_date (the
-- circles UPDATE policy already limits that to owner/admin).

create or replace function public.circle_is_open(p_circle_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((
    select not (c.timeframe_kind = 'time_boxed' and c.end_date is not null and c.end_date <= now())
    from public.circles c where c.id = p_circle_id
  ), false);
$$;
revoke all on function public.circle_is_open(uuid) from public, anon;
grant execute on function public.circle_is_open(uuid) to authenticated;

create policy "Closed circles take no check-offs"
  on public.circle_task_completions as restrictive for insert
  with check (public.circle_is_open(circle_id));

create policy "Closed circles take no contributions"
  on public.circle_contributions as restrictive for insert
  with check (public.circle_is_open(circle_id));

create policy "Closed circles take no clips"
  on public.story_posts as restrictive for insert
  with check (circle_id is null or public.circle_is_open(circle_id));

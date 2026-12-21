create table if not exists public.mutes (
  muter_id text not null,
  muted_id text not null,
  created_at timestamptz not null default now(),
  primary key (muter_id, muted_id),
  constraint mutes_no_self check (muter_id <> muted_id)
);

alter table public.mutes enable row level security;

create policy "Own mutes" on public.mutes
  for all
  using (muter_id = public.user_id())
  with check (muter_id = public.user_id());

create index if not exists mutes_muter_idx on public.mutes (muter_id);

create or replace function public.is_muted(other_id text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.mutes m
    where m.muter_id = public.user_id() and m.muted_id = other_id
  );
$function$;

revoke execute on function public.is_muted(text) from anon;

create table if not exists public.notification_preferences (
  user_id text primary key,
  disabled_kinds text[] not null default '{}',
  updated_at timestamptz not null default now()
);

alter table public.notification_preferences enable row level security;

create policy "Own notification preferences" on public.notification_preferences
  for all
  using (user_id = public.user_id())
  with check (user_id = public.user_id());

drop policy if exists "Delete my comments" on public.story_comments;

create policy "Delete my comment, or any on my story" on public.story_comments
  for delete
  using (
    user_id = public.user_id()
    or exists (
      select 1 from public.story_posts p
      where p.id = story_comments.post_id
        and p.author_id = public.user_id()
    )
  );
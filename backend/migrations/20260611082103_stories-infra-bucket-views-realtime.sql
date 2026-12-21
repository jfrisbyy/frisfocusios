-- Helper: do two users share any circle?
create or replace function shares_circle_with(other_id text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from circle_members a
    join circle_members b on a.circle_id = b.circle_id
    where a.user_id = user_id() and b.user_id = other_id
  );
$$;

-- Stories storage bucket (private, signed URLs)
insert into storage.buckets (id, name, public)
values ('stories', 'stories', false)
on conflict (id) do nothing;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'Stories upload own prefix') then
    create policy "Stories upload own prefix" on storage.objects for insert
      with check (bucket_id = 'stories' and (storage.foldername(name))[1] = user_id());
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'Stories read own friends or circle') then
    create policy "Stories read own friends or circle" on storage.objects for select
      using (
        bucket_id = 'stories' and (
          (storage.foldername(name))[1] = user_id()
          or are_friends((storage.foldername(name))[1])
          or shares_circle_with((storage.foldername(name))[1])
        )
      );
  end if;
  if not exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects' and policyname = 'Stories delete own prefix') then
    create policy "Stories delete own prefix" on storage.objects for delete
      using (bucket_id = 'stories' and (storage.foldername(name))[1] = user_id());
  end if;
end $$;

-- Story views (real seen-by)
create table if not exists story_views (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references story_posts(id) on delete cascade,
  viewer_id text not null references profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (post_id, viewer_id)
);
alter table story_views enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where tablename = 'story_views' and policyname = 'Record my own views') then
    create policy "Record my own views" on story_views for insert
      with check (viewer_id = user_id() and can_see_story(post_id));
  end if;
  if not exists (select 1 from pg_policies where tablename = 'story_views' and policyname = 'Author or viewer reads views') then
    create policy "Author or viewer reads views" on story_views for select
      using (
        viewer_id = user_id()
        or exists (select 1 from story_posts p where p.id = story_views.post_id and p.author_id = user_id())
      );
  end if;
end $$;

-- Realtime publication for all synced social tables
do $$
declare t text;
begin
  foreach t in array array['story_posts','story_likes','story_comments','story_views','cheers','pacts','pact_tasks','pact_completions','focus_blocks','focus_participants'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = t) then
      execute format('alter publication supabase_realtime add table %I', t);
    end if;
  end loop;
end $$;
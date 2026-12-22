-- Circle governance lives on the server (REQ-187, REQ-357, VISION §15).
--
-- "Members can propose tasks", the task-request queue, layer changes and the
-- chapter timeline were local-only on one device. They move into synced
-- tables every member reads and only the owner or an admin writes:
--   * circles.members_can_propose: a circle setting (the circles UPDATE
--     policy already limits writes to owner/admin);
--   * circles.type now admits every shape (witness / parallel / collective /
--     hybrid), so adding or setting aside a layer is a synced type change;
--   * circle_task_requests: a member proposes (only while proposals are on);
--     the owner or an admin approves or rejects;
--   * circle_chapters: the "Our story" timeline. Owner/admin record and close
--     chapters; nobody deletes one ("Nothing here is ever deleted").

alter table public.circles drop constraint if exists circles_type_check;
alter table public.circles add constraint circles_type_check
  check (type = any (array['witness', 'parallel', 'collective', 'hybrid']));

alter table public.circles
  add column if not exists members_can_propose boolean not null default false;

create or replace function public.circle_allows_proposals(p_circle_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((select c.members_can_propose from public.circles c where c.id = p_circle_id), false);
$$;
revoke all on function public.circle_allows_proposals(uuid) from public, anon;
grant execute on function public.circle_allows_proposals(uuid) to authenticated;

create table if not exists public.circle_task_requests (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles(id) on delete cascade,
  requester_id text not null references public.profiles(id) on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 200),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  responded_at timestamptz
);
create index if not exists circle_task_requests_circle_idx on public.circle_task_requests (circle_id, created_at);
create index if not exists circle_task_requests_requester_idx on public.circle_task_requests (requester_id);
alter table public.circle_task_requests enable row level security;

create policy "Members read task requests"
  on public.circle_task_requests for select
  using (public.is_circle_member(circle_id));
create policy "Members propose while proposals are on"
  on public.circle_task_requests for insert
  with check (
    requester_id = public.user_id()
    and status = 'pending'
    and responded_at is null
    and public.is_circle_member(circle_id)
    and (public.circle_allows_proposals(circle_id)
         or public.my_circle_role(circle_id) in ('owner', 'admin'))
  );
create policy "Owner or admin answer task requests"
  on public.circle_task_requests for update
  using (public.my_circle_role(circle_id) in ('owner', 'admin'))
  with check (public.my_circle_role(circle_id) in ('owner', 'admin'));
create policy "Suspended accounts cannot create"
  on public.circle_task_requests as restrictive for insert
  with check (not public.is_suspended(public.user_id()));

create table if not exists public.circle_chapters (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles(id) on delete cascade,
  layers text[] not null default '{}',
  title text not null,
  detail text,
  outcome text not null default 'ongoing' check (outcome in ('ongoing', 'completed', 'set_aside', 'returned')),
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  actor_id text references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists circle_chapters_circle_idx on public.circle_chapters (circle_id, started_at);
create index if not exists circle_chapters_actor_idx on public.circle_chapters (actor_id);
alter table public.circle_chapters enable row level security;

create policy "Members read chapters"
  on public.circle_chapters for select
  using (public.is_circle_member(circle_id));
create policy "Owner or admin record chapters"
  on public.circle_chapters for insert
  with check (public.my_circle_role(circle_id) in ('owner', 'admin'));
create policy "Owner or admin close chapters"
  on public.circle_chapters for update
  using (public.my_circle_role(circle_id) in ('owner', 'admin'))
  with check (public.my_circle_role(circle_id) in ('owner', 'admin'));
-- No delete policy: a chapter is history.

grant select, insert, update on public.circle_task_requests to authenticated;
grant select, insert, update on public.circle_chapters to authenticated;

alter publication supabase_realtime add table public.circle_task_requests;
alter publication supabase_realtime add table public.circle_chapters;

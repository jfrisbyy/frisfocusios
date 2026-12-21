create table if not exists circle_invitations (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references circles(id) on delete cascade,
  inviter_id text not null references profiles(id),
  invitee_id text not null references profiles(id),
  status text not null default 'pending',
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  unique (circle_id, invitee_id)
);

alter table circle_invitations enable row level security;

drop policy if exists "Read invites I'm part of or for my circles" on circle_invitations;
create policy "Read invites I'm part of or for my circles"
  on circle_invitations for select
  using (invitee_id = user_id() or inviter_id = user_id() or is_circle_member(circle_id));

drop policy if exists "Members invite to their circles" on circle_invitations;
create policy "Members invite to their circles"
  on circle_invitations for insert
  with check (inviter_id = user_id() and is_circle_member(circle_id));

drop policy if exists "Invitee or inviter respond" on circle_invitations;
create policy "Invitee or inviter respond"
  on circle_invitations for update
  using (invitee_id = user_id() or inviter_id = user_id())
  with check (invitee_id = user_id() or inviter_id = user_id());

drop policy if exists "Invitee or inviter remove invite" on circle_invitations;
create policy "Invitee or inviter remove invite"
  on circle_invitations for delete
  using (invitee_id = user_id() or inviter_id = user_id());

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'circle_invitations'
  ) then
    execute 'alter publication supabase_realtime add table public.circle_invitations';
  end if;
end $$;
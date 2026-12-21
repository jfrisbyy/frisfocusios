-- A user can add THEMSELVES to a circle they hold an invitation to
-- (mirrors how accepting a friend request creates the friendship).
drop policy if exists "Join a circle I was invited to" on circle_members;
create policy "Join a circle I was invited to"
  on circle_members for insert
  with check (
    user_id = user_id()
    and exists (
      select 1 from circle_invitations i
      where i.circle_id = circle_members.circle_id
        and i.invitee_id = user_id()
        and i.status in ('pending', 'accepted')
    )
  );

-- Invitees can read the circle they've been invited to (its name and
-- goal) before they decide to join.
drop policy if exists "Invitees can read the circle" on circles;
create policy "Invitees can read the circle"
  on circles for select
  using (
    exists (
      select 1 from circle_invitations i
      where i.circle_id = circles.id
        and i.invitee_id = user_id()
        and i.status = 'pending'
    )
  );
-- Invite-and-accept everywhere (REQ-175, REQ-177, VISION §15 Decision).
--
-- No path adds someone to a circle without their accepting:
--   * "Owner or admin add members" let an owner or admin write a
--     circle_members row for anyone. It goes; every remaining INSERT path is
--     a self-insert (the creator seating themselves, accepting an invitation,
--     joining an open public circle, or joining after an approved request).
--   * Only the invitee answers an invitation. The inviter could set an invite
--     to 'accepted' or 'declined' for the other person; now the inviter can
--     only put it back to 'pending' (a re-invite) or withdraw it (delete).
--   * Approving a join request goes through approve_circle_join_request: the
--     requester already asked (their accept), and the owner/admin's approval
--     seats them as a plain member in one transaction.

drop policy if exists "Owner or admin add members" on public.circle_members;
create policy "Creator seats themselves as owner"
  on public.circle_members
  for insert
  with check (user_id = public.user_id() and role = 'owner' and public.owns_circle(circle_id));

drop policy if exists "Invitee or inviter respond" on public.circle_invitations;
create policy "Invitee responds"
  on public.circle_invitations
  for update
  using (invitee_id = public.user_id())
  with check (invitee_id = public.user_id());
create policy "Inviter re-invites"
  on public.circle_invitations
  for update
  using (inviter_id = public.user_id())
  with check (inviter_id = public.user_id() and status = 'pending' and responded_at is null);

create or replace function public.approve_circle_join_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  r public.circle_join_requests%rowtype;
begin
  select * into r from public.circle_join_requests where id = p_request_id;
  if not found then
    raise exception 'no such request' using errcode = 'P0002';
  end if;
  if coalesce(public.my_circle_role(r.circle_id), '') not in ('owner', 'admin') then
    raise exception 'only the owner or an admin approves requests' using errcode = '42501';
  end if;
  if r.status <> 'pending' then
    raise exception 'request already answered' using errcode = '22023';
  end if;
  update public.circle_join_requests
     set status = 'approved', responded_at = now()
   where id = p_request_id;
  insert into public.circle_members (circle_id, user_id, role)
  values (r.circle_id, r.requester_id, 'member')
  on conflict (circle_id, user_id) do nothing;
end $$;

revoke all on function public.approve_circle_join_request(uuid) from public, anon;
grant execute on function public.approve_circle_join_request(uuid) to authenticated;

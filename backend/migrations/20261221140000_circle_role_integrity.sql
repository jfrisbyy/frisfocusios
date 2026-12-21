-- Circle roles follow §15 in the database, not just in the app (REQ-181).
--
-- The removal policy ("Leave, or be removed by owner or admin") is only as
-- good as the roles it reads, and nothing stopped a caller from writing their
-- own role: every self-join path (open public circle, accepted invitation,
-- approved request) let the joiner pick role = 'owner' or 'admin', an admin
-- could add someone as admin or owner, and the owner's role UPDATE could mint a
-- second owner or demote the owner row, splitting circle_members from
-- circles.owner_id (the split transfer_circle_ownership exists to prevent).
--
-- These policies are RESTRICTIVE, so they narrow every existing permissive
-- path without rewriting it:
--   * a new row is a plain member, unless it is the circle's owner seating
--     themselves as 'owner' (circle creation), or the owner adding an 'admin';
--   * the owner row can't be updated, and no update can make a row 'owner'.
--     Ownership moves only through transfer_circle_ownership (SECURITY
--     DEFINER, runs as the table owner, unaffected by RLS).
-- App paths are unchanged: CircleGraphService seats the creator as owner,
-- joins and approvals insert 'member', and setRole only toggles admin/member.

drop policy if exists "New members join as plain members" on public.circle_members;
create policy "New members join as plain members"
  on public.circle_members
  as restrictive
  for insert
  with check (
    role = 'member'
    or (role = 'owner' and user_id = public.user_id() and public.owns_circle(circle_id))
    or (role = 'admin' and public.my_circle_role(circle_id) = 'owner')
  );

drop policy if exists "Owner row moves only by transfer" on public.circle_members;
create policy "Owner row moves only by transfer"
  on public.circle_members
  as restrictive
  for update
  using (role <> 'owner')
  with check (role <> 'owner');

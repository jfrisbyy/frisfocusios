-- A public circle shows non-members only its discover listing (REQ-356, §15).
--
-- "Anyone can read public circles" let any caller, anon included, select the
-- raw circles row of every public circle: owner_id, header_url and the rest,
-- beyond the headline fields discover_public_circles returns (and that RPC is
-- already closed to anon). Members keep reading their circles through
-- "Members read their circles"; invitees through "Invitees can read the
-- circle"; non-members browse with discover_public_circles.
--
-- The two join policies looked the circle's visibility/join rule up with a
-- subquery that relied on that public read. They now ask circle_join_rule(),
-- a SECURITY DEFINER helper that returns only the join rule of a public
-- circle (null for private or missing), so Join instantly and Ask to join keep
-- working without exposing the row.

create or replace function public.circle_join_rule(p_circle_id uuid)
returns text
language sql
stable
security definer
set search_path to 'public'
as $function$
  select c.join_rule from public.circles c
  where c.id = p_circle_id and c.visibility = 'public';
$function$;

revoke execute on function public.circle_join_rule(uuid) from public;
revoke execute on function public.circle_join_rule(uuid) from anon;
grant execute on function public.circle_join_rule(uuid) to authenticated;

drop policy if exists "Join an open public circle" on public.circle_members;
create policy "Join an open public circle"
  on public.circle_members
  for insert
  with check (
    user_id = public.user_id()
    and public.circle_join_rule(circle_id) = 'open'
  );

drop policy if exists "Request to join a public approval circle" on public.circle_join_requests;
create policy "Request to join a public approval circle"
  on public.circle_join_requests
  for insert
  with check (
    requester_id = public.user_id()
    and public.circle_join_rule(circle_id) = 'approval'
    and not public.is_circle_member(circle_id)
  );

drop policy if exists "Anyone can read public circles" on public.circles;

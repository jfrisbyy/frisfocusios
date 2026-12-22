-- Friend requests: only the right party may perform each action
-- (REQ-163, VISION.md §13 "Requests: incoming (accept / decline) and sent
-- (cancel)"). Before this, the requester could mark their own request
-- accepted, either side could rewrite who a request was between, and an
-- old accepted request let the addressee recreate a friendship the other
-- person had since removed.
--
--  • send: as myself, to someone without a block, and only as pending
--  • accept / decline: the addressee only
--  • ask again (an upsert after a decline): the requester, back to pending
--  • cancel: the requester deletes it (either side may still delete, which
--    block uses to clear requests both ways)
--  • the two people on a request never change
--  • a friendship is created only by the addressee of a pending request

drop policy if exists "Send requests as myself" on public.friend_requests;
create policy "Send requests as myself"
  on public.friend_requests for insert
  with check (user_id() = requester_id and status = 'pending' and not is_blocked(addressee_id));

drop policy if exists "Respond to or cancel my requests" on public.friend_requests;
drop policy if exists "Answer requests sent to me" on public.friend_requests;
create policy "Answer requests sent to me"
  on public.friend_requests for update
  using (user_id() = addressee_id)
  with check (user_id() = addressee_id and status in ('accepted', 'declined'));

drop policy if exists "Ask again as the requester" on public.friend_requests;
create policy "Ask again as the requester"
  on public.friend_requests for update
  using (user_id() = requester_id)
  with check (user_id() = requester_id and status = 'pending' and not is_blocked(addressee_id));

create or replace function public.friend_request_guard()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  if new.requester_id is distinct from old.requester_id
     or new.addressee_id is distinct from old.addressee_id then
    raise exception 'a friend request''s people cannot change' using errcode = 'insufficient_privilege';
  end if;
  if new.status is distinct from old.status then
    new.responded_at := case when new.status = 'pending' then null else now() end;
  end if;
  return new;
end
$function$;

drop trigger if exists friend_request_guard on public.friend_requests;
create trigger friend_request_guard
  before update on public.friend_requests
  for each row execute function public.friend_request_guard();

drop policy if exists "Create friendship when I accept a request" on public.friendships;
create policy "Create friendship when I accept a request"
  on public.friendships for insert
  with check (
    (user_id() = user_a or user_id() = user_b)
    and exists (
      select 1 from public.friend_requests r
      where r.status = 'pending'
        and r.addressee_id = user_id()
        and ((r.requester_id = user_a and r.addressee_id = user_b)
          or (r.requester_id = user_b and r.addressee_id = user_a))
    )
  );

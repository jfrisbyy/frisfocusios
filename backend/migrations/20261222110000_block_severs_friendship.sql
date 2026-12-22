-- Block severs the relationship in the database itself (REQ-244, VISION.md §23).
-- The app also deletes the friendship and requests after it writes a block, but
-- that is a second round trip that can fail half way. Doing it here makes the
-- block atomic: the moment the row exists, the friendship and any request
-- between the two people, in either direction, are gone. Everything else a
-- block shuts off (messages, requests, stories, storage, season cards) is
-- already enforced by the is_blocked() policies.
create or replace function public.block_severs_friendship()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  delete from public.friendships
   where user_a = least(new.blocker_id, new.blocked_id)
     and user_b = greatest(new.blocker_id, new.blocked_id);
  delete from public.friend_requests
   where (requester_id = new.blocker_id and addressee_id = new.blocked_id)
      or (requester_id = new.blocked_id and addressee_id = new.blocker_id);
  return new;
end
$function$;

revoke all on function public.block_severs_friendship() from public, anon, authenticated;

drop trigger if exists block_severs_friendship on public.blocks;
create trigger block_severs_friendship
  after insert on public.blocks
  for each row execute function public.block_severs_friendship();

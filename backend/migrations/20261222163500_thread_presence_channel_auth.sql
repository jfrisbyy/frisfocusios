-- Thread presence is private to the pair (VISION.md §19).
--
-- The app joins a PRIVATE Realtime channel per 1:1 thread, named
-- `thread:<a>:<b>` with the two account ids sorted. Realtime authorizes a
-- private channel by checking RLS on realtime.messages with
-- realtime.topic() set to the channel being joined: SELECT to receive,
-- INSERT to track/broadcast. These policies admit only the two people the
-- topic names, never across a block, and nobody to any other topic shape.

create or replace function public.thread_channel_allowed(topic text)
returns boolean
language sql
stable
set search_path to 'public', 'pg_catalog'
as $$
  select coalesce(
    array_length(string_to_array(topic, ':'), 1) = 3
    and split_part(topic, ':', 1) = 'thread'
    and split_part(topic, ':', 2) <> ''
    and split_part(topic, ':', 2) < split_part(topic, ':', 3)
    and user_id() in (split_part(topic, ':', 2), split_part(topic, ':', 3))
    and not is_blocked(
      case when user_id() = split_part(topic, ':', 2)
           then split_part(topic, ':', 3)
           else split_part(topic, ':', 2) end),
    false);
$$;

revoke all on function public.thread_channel_allowed(text) from public, anon;
grant execute on function public.thread_channel_allowed(text) to authenticated, service_role;

drop policy if exists "Thread pair receives presence" on realtime.messages;
create policy "Thread pair receives presence"
  on realtime.messages for select
  to authenticated
  using (
    realtime.messages.extension in ('presence', 'broadcast')
    and public.thread_channel_allowed(realtime.topic())
  );

drop policy if exists "Thread pair tracks presence" on realtime.messages;
create policy "Thread pair tracks presence"
  on realtime.messages for insert
  to authenticated
  with check (
    realtime.messages.extension in ('presence', 'broadcast')
    and public.thread_channel_allowed(realtime.topic())
  );

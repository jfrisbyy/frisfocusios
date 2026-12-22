-- Thread presence channels are private to the pair (REQ-219, VISION.md §19).
-- Realtime admits a private channel by checking RLS on realtime.messages
-- with realtime.topic() = the channel: SELECT to receive, INSERT to track.
-- pa and pb are in a thread; pt is a friend of both (friendship grants
-- nothing); pa has blocked px.
insert into public.profiles (id, name) values ('pa', 'A'), ('pb', 'B'), ('pt', 'T'), ('px', 'X');
insert into public.friendships (user_a, user_b) values ('pa', 'pb'), ('pa', 'pt'), ('pb', 'pt'), ('pa', 'px');
insert into public.blocks (blocker_id, blocked_id) values ('pa', 'px');

-- What each joined phone has tracked on the pair's channel (written as the server).
insert into realtime.messages (topic, extension, event, payload, private) values
  ('thread:pa:pb', 'presence', 'track', '{"user_id":"pa","status":"here"}', true),
  ('thread:pa:pb', 'presence', 'track', '{"user_id":"pb","status":"typing"}', true);

-- Join `topic` as `who`: can they receive (select) and track (insert)?
create function pg_temp.can_receive(who text, topic text) returns boolean language plpgsql as $$
declare ok boolean;
begin
  perform set_config('realtime.topic', topic, true);
  perform public._test_as(who);
  ok := exists (select 1 from realtime.messages where realtime.messages.topic = can_receive.topic);
  reset role;
  return ok;
end $$;

create function pg_temp.can_track(who text, topic text) returns boolean language plpgsql as $$
begin
  perform set_config('realtime.topic', topic, true);
  perform public._test_as(who);
  begin
    insert into realtime.messages (topic, extension, event, payload, private)
      values (topic, 'presence', 'track', json_build_object('user_id', who, 'status', 'here')::jsonb, true);
  exception when insufficient_privilege then
    reset role;
    return false;
  end;
  reset role;
  return true;
end $$;

do $$
begin
  -- Both people in the thread receive each other and can track.
  assert pg_temp.can_receive('pa', 'thread:pa:pb'), 'a participant cannot receive the pair''s presence';
  assert pg_temp.can_receive('pb', 'thread:pa:pb'), 'the other participant cannot receive the pair''s presence';
  assert pg_temp.can_track('pa', 'thread:pa:pb'), 'a participant cannot track presence';
  assert pg_temp.can_track('pb', 'thread:pa:pb'), 'the other participant cannot track presence';

  -- A third user is refused: sees nothing, can't track.
  assert not pg_temp.can_receive('pt', 'thread:pa:pb'), 'a third user received the pair''s presence';
  assert not pg_temp.can_track('pt', 'thread:pa:pb'), 'a third user tracked on the pair''s channel';

  -- Anon is refused.
  assert not pg_temp.can_receive(null, 'thread:pa:pb'), 'anon received the pair''s presence';
  assert not pg_temp.can_track(null, 'thread:pa:pb'), 'anon tracked on the pair''s channel';

  -- Only the sorted pair topic: a reversed or padded topic is no room at all.
  assert not pg_temp.can_track('pa', 'thread:pb:pa'), 'an unsorted pair topic was accepted';
  assert not pg_temp.can_track('pt', 'thread:pa:pb:pt'), 'a topic with an extra member was accepted';
  assert not pg_temp.can_track('pt', 'thread:pt:pt'), 'a self topic was accepted';
  assert not pg_temp.can_track('pa', 'circle:pa:pb'), 'another topic kind was accepted';

  -- Across a block, neither side can open a thread room.
  assert not pg_temp.can_track('pa', 'thread:pa:px'), 'the blocker opened presence with the blocked person';
  assert not pg_temp.can_track('px', 'thread:pa:px'), 'the blocked person opened presence with the blocker';

  -- Being refused leaves nothing behind.
  assert (select count(*) from realtime.messages where topic = 'thread:pa:pb') = 4,
    'refused tracks wrote to the pair''s channel';
end $$;

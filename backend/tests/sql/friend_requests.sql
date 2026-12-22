-- Friend requests: accept, decline and cancel leave the right rows for
-- both people, and only the right party may do each (REQ-163, VISION §13).
-- fr-a asks fr-b (accepted), fr-a asks fr-c (declined, then asked again
-- and cancelled). fr-x is a stranger to all of it.
insert into public.profiles (id, name) values
  ('fr-a', 'Asker'), ('fr-b', 'Bea'), ('fr-c', 'Cal'), ('fr-x', 'Stranger');

do $$
declare
  rid uuid;
  rid2 uuid;
  n bigint;
  s text;
begin
  -- Sending: only as myself, only pending.
  perform public._test_as('fr-a');
  insert into public.friend_requests (requester_id, addressee_id) values ('fr-a', 'fr-b') returning id into rid;
  begin
    insert into public.friend_requests (requester_id, addressee_id) values ('fr-c', 'fr-a');
    assert false, 'sent a request as someone else';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.friend_requests (requester_id, addressee_id, status) values ('fr-a', 'fr-c', 'accepted');
    assert false, 'sent a request already accepted';
  exception when insufficient_privilege then null;
  end;

  -- The requester cannot accept their own request or make the friendship.
  begin
    update public.friend_requests set status = 'accepted' where id = rid;
    assert false, 'the requester accepted their own request';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.friendships (user_a, user_b) values ('fr-a', 'fr-b');
    assert false, 'the requester created the friendship';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- A stranger can neither see nor touch it.
  perform public._test_as('fr-x');
  assert not exists (select 1 from public.friend_requests), 'a stranger saw a request';
  update public.friend_requests set status = 'accepted' where id = rid;
  delete from public.friend_requests where id = rid;
  reset role;
  select status into s from public.friend_requests where id = rid;
  assert s = 'pending', format('a stranger changed the request to %s', s);

  -- The addressee sees it, cannot rewrite who it is between, and accepts.
  perform public._test_as('fr-b');
  assert exists (select 1 from public.friend_requests where id = rid and addressee_id = 'fr-b'), 'Bea cannot see the request';
  begin
    update public.friend_requests set requester_id = 'fr-x' where id = rid;
    assert false, 'the addressee rewrote the requester';
  exception when insufficient_privilege then null;
  end;
  insert into public.friendships (user_a, user_b) values ('fr-a', 'fr-b');
  update public.friend_requests set status = 'accepted' where id = rid;
  reset role;
  assert (select status from public.friend_requests where id = rid) = 'accepted', 'accept did not stick';
  assert (select responded_at from public.friend_requests where id = rid) is not null, 'accept has no responded_at';

  -- Both sides see the friendship.
  perform public._test_as('fr-a');
  assert exists (select 1 from public.friendships where user_a = 'fr-a' and user_b = 'fr-b'), 'Asker does not see the friendship';
  reset role;
  perform public._test_as('fr-b');
  assert exists (select 1 from public.friendships where user_a = 'fr-a' and user_b = 'fr-b'), 'Bea does not see the friendship';
  reset role;

  -- Decline: only the addressee, and a declined request makes no friendship.
  perform public._test_as('fr-a');
  insert into public.friend_requests (requester_id, addressee_id) values ('fr-a', 'fr-c') returning id into rid2;
  begin
    update public.friend_requests set status = 'declined' where id = rid2;
    assert false, 'the requester declined their own request';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('fr-c');
  update public.friend_requests set status = 'declined' where id = rid2;
  begin
    insert into public.friendships (user_a, user_b) values ('fr-a', 'fr-c');
    assert false, 'a declined request made a friendship';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('fr-a');
  select status into s from public.friend_requests where id = rid2;
  assert s = 'declined', format('Asker sees the declined request as %s', s);
  assert not exists (select 1 from public.friendships where user_b = 'fr-c'), 'decline left a friendship';

  -- Ask again (the upsert the app sends), then cancel.
  insert into public.friend_requests (requester_id, addressee_id, status) values ('fr-a', 'fr-c', 'pending')
    on conflict (requester_id, addressee_id) do update set status = excluded.status;
  assert (select status from public.friend_requests where id = rid2) = 'pending', 'asking again did not reset to pending';
  delete from public.friend_requests where id = rid2 and requester_id = 'fr-a';
  get diagnostics n = row_count;
  assert n = 1, 'the requester could not cancel';
  reset role;
  perform public._test_as('fr-c');
  assert not exists (select 1 from public.friend_requests where requester_id = 'fr-a'), 'a cancelled request is still in Cal''s inbox';
  reset role;

  -- Unfriend, then the old accepted request cannot bring it back.
  perform public._test_as('fr-a');
  delete from public.friendships where user_a = 'fr-a' and user_b = 'fr-b';
  reset role;
  perform public._test_as('fr-b');
  begin
    insert into public.friendships (user_a, user_b) values ('fr-a', 'fr-b');
    assert false, 'an old accepted request recreated a removed friendship';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

-- Mute is silent (REQ-245, VISION.md §23): A mutes B. B cannot tell from
-- anything the database gives B; A's mute list (which the feed and send-push
-- filter on) has B; the friendship, the thread, profiles and stories stay.
insert into public.profiles (id, name) values ('mu-a', 'A'), ('mu-b', 'B');
insert into public.friendships (user_a, user_b) values ('mu-a', 'mu-b');
insert into public.direct_messages (sender_id, recipient_id, body) values
  ('mu-a', 'mu-b', 'hi B'), ('mu-b', 'mu-a', 'hi A');
insert into public.story_posts (author_id, caption) values ('mu-b', 'B story'), ('mu-a', 'A story');

do $$
declare n int;
begin
  -- A mutes B as A.
  perform public._test_as('mu-a');
  insert into public.mutes (muter_id, muted_id) values ('mu-a', 'mu-b');
  assert public.is_muted('mu-b'), 'A''s mute of B does not register';
  assert (select array_agg(muted_id) from public.mutes) = array['mu-b'], 'A cannot read the mute list the feed filters on';
  -- Friendship, thread, profile and B's story are still A's to see.
  assert (select count(*) from public.friendships) = 1, 'mute removed the friendship for A';
  assert (select count(*) from public.direct_messages) = 2, 'mute hid the thread from A';
  assert exists (select 1 from public.profiles where id = 'mu-b'), 'mute hid B''s profile from A';
  assert exists (select 1 from public.story_posts where author_id = 'mu-b'), 'B''s story row vanished for A (the feed filter is client-side)';
  reset role;

  -- B cannot tell.
  perform public._test_as('mu-b');
  assert not exists (select 1 from public.mutes), 'B can see A''s mute';
  assert not public.is_muted('mu-a'), 'is_muted reveals A''s mute to B';
  assert (select count(*) from public.friendships) = 1, 'B lost the friendship';
  assert (select count(*) from public.direct_messages) = 2, 'B lost the thread';
  assert exists (select 1 from public.profiles where id = 'mu-a'), 'B lost A''s profile';
  assert exists (select 1 from public.story_posts where author_id = 'mu-a'), 'B lost A''s story';
  assert not public.is_blocked('mu-a'), 'a mute looks like a block to B';
  -- B can still message A, and B's own (empty) mute list is all B sees.
  insert into public.direct_messages (sender_id, recipient_id, body) values ('mu-b', 'mu-a', 'still here');
  delete from public.mutes where muter_id = 'mu-a';
  get diagnostics n = row_count; assert n = 0, 'B removed A''s mute';
  begin
    insert into public.mutes (muter_id, muted_id) values ('mu-a', 'mu-b');
    assert false, 'B wrote a mute row for A';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Data is intact; anon cannot ask is_muted.
  assert (select count(*) from public.mutes where muter_id = 'mu-a' and muted_id = 'mu-b') = 1, 'A''s mute was lost';
  assert (select count(*) from public.direct_messages) = 3, 'B''s message to A was not stored';
  perform public._test_as(null);
  begin
    perform public.is_muted('mu-b');
    assert false, 'anon called is_muted';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Unmute is A's alone and silent too.
  perform public._test_as('mu-a');
  delete from public.mutes where muted_id = 'mu-b';
  get diagnostics n = row_count; assert n = 1, 'A could not unmute B';
  assert not public.is_muted('mu-b'), 'unmute did not stick';
  reset role;
end $$;

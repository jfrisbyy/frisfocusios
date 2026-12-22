-- Block takes effect at once (REQ-244, VISION.md §23). A blocks B (a friend
-- with requests pending in both directions): the friendship and both requests
-- are gone, B cannot message, request, read A's stories (table or storage) or
-- A's season card, and A cannot see B's either. A friend C is untouched.
insert into public.profiles (id, name) values ('be-a', 'A'), ('be-b', 'B'), ('be-c', 'C');
insert into public.friendships (user_a, user_b) values ('be-a', 'be-b'), ('be-a', 'be-c');
insert into public.friend_requests (requester_id, addressee_id, status) values
  ('be-a', 'be-b', 'pending'), ('be-b', 'be-a', 'pending');
insert into public.story_posts (id, author_id, caption, media_path, media_kind) values
  ('e1000000-0000-0000-0000-000000000001', 'be-a', 'A story', 'be-a/e1000000-0000-0000-0000-000000000001.jpg', 'photo'),
  ('e1000000-0000-0000-0000-000000000002', 'be-b', 'B story', 'be-b/e1000000-0000-0000-0000-000000000002.jpg', 'photo');
insert into storage.objects (bucket_id, name, owner_id, metadata) values
  ('stories', 'be-a/e1000000-0000-0000-0000-000000000001.jpg', 'be-a', '{"size": 1000, "mimetype": "image/jpeg"}'),
  ('stories', 'be-b/e1000000-0000-0000-0000-000000000002.jpg', 'be-b', '{"size": 1000, "mimetype": "image/jpeg"}');
insert into public.season_cards (user_id, card) values
  ('be-a', '{"seasonName":"A season"}'), ('be-b', '{"seasonName":"B season"}');

do $$
begin
  -- Before the block B reads A's story and card.
  perform public._test_as('be-b');
  assert exists (select 1 from public.story_posts where author_id = 'be-a'), 'setup: B cannot read A''s story before the block';
  assert exists (select 1 from public.get_season_cards(array['be-a'])), 'setup: B cannot read A''s card before the block';
  reset role;

  -- A blocks B.
  perform public._test_as('be-a');
  insert into public.blocks (blocker_id, blocked_id) values ('be-a', 'be-b');
  reset role;

  assert not exists (select 1 from public.friendships where 'be-b' in (user_a, user_b)), 'the friendship with the blocked person survived';
  assert not exists (select 1 from public.friend_requests where 'be-b' in (requester_id, addressee_id)), 'a pending request with the blocked person survived';
  assert exists (select 1 from public.friendships where user_a = 'be-a' and user_b = 'be-c'), 'blocking B removed A''s friendship with C';

  -- B is shut out of A.
  perform public._test_as('be-b');
  begin
    insert into public.direct_messages (sender_id, recipient_id, body) values ('be-b', 'be-a', 'hello?');
    assert false, 'B messaged the person who blocked them';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.friend_requests (requester_id, addressee_id, status) values ('be-b', 'be-a', 'pending');
    assert false, 'B sent a request to the person who blocked them';
  exception when insufficient_privilege then null;
  end;
  assert not exists (select 1 from public.story_posts where author_id = 'be-a'), 'B reads A''s story row';
  assert not exists (select 1 from storage.objects where bucket_id = 'stories' and name like 'be-a/%'), 'B reads A''s story media';
  assert not exists (select 1 from public.get_season_cards(array['be-a'])), 'B reads A''s season card';
  reset role;

  -- And A no longer sees B's.
  perform public._test_as('be-a');
  assert not exists (select 1 from public.story_posts where author_id = 'be-b'), 'A reads the blocked person''s story row';
  assert not exists (select 1 from storage.objects where bucket_id = 'stories' and name like 'be-b/%'), 'A reads the blocked person''s story media';
  assert not exists (select 1 from public.get_season_cards(array['be-b'])), 'A reads the blocked person''s card';
  reset role;

  -- C, still a friend, is unaffected.
  perform public._test_as('be-c');
  assert exists (select 1 from public.story_posts where author_id = 'be-a'), 'C lost A''s story';
  assert exists (select 1 from public.get_season_cards(array['be-a'])), 'C lost A''s card';
  reset role;
end $$;

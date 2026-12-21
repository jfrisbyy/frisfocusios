-- Season cards are friends-only, block-aware and tiered (REQ-172, VISION.md §12, §14).
-- own publishes a card. open is a friend at the default tier, quiet a friend
-- set to Quiet, blk a friend in a block relationship, stranger is no friend.
insert into public.profiles (id, name) values
  ('sc-own', 'Owner'), ('sc-open', 'Open'), ('sc-quiet', 'Quiet'),
  ('sc-blk', 'Blocked'), ('sc-stranger', 'Stranger');
insert into public.friendships (user_a, user_b) values
  ('sc-open', 'sc-own'), ('sc-own', 'sc-quiet'), ('sc-blk', 'sc-own');
insert into public.blocks (blocker_id, blocked_id) values ('sc-own', 'sc-blk');
insert into public.share_tiers (owner_id, friend_id, tier) values ('sc-own', 'sc-quiet', 'quiet');
insert into public.season_cards (user_id, card) values ('sc-own', jsonb_build_object(
  'coverId', 'forest', 'accentHex', '#ffaa00', 'seasonName', 'Spring build',
  'seasonStartDate', '2026-12-01', 'seasonLengthDays', 90, 'moodLine', 'steady',
  'intention', 'Ship the app', 'milestonesDone', 2, 'milestonesTotal', 5,
  'milestones', jsonb_build_array(jsonb_build_object('title', 'Beta')),
  'pastSeasons', jsonb_build_array(jsonb_build_object('name', 'Autumn')),
  'lifetimeDays', 120)::text);

do $$
declare
  c jsonb;
  t text;
  k text;
begin
  -- Not a friend: nothing.
  perform public._test_as('sc-stranger');
  assert not exists (select 1 from public.get_season_cards(array['sc-own'])), 'a non-friend read the card';
  assert not exists (select 1 from public.season_cards), 'a non-friend read the season_cards table';
  reset role;

  -- Blocked friend: nothing, whichever side blocked.
  perform public._test_as('sc-blk');
  assert not exists (select 1 from public.get_season_cards(array['sc-own'])), 'a blocked friend read the card';
  reset role;
  insert into public.season_cards (user_id, card) values ('sc-blk', '{"seasonName":"Theirs"}');
  perform public._test_as('sc-own');
  assert not exists (select 1 from public.get_season_cards(array['sc-blk'])), 'the blocker read the blocked friend''s card';
  reset role;

  -- Quiet friend: the card without milestones, intention, past seasons or counts.
  perform public._test_as('sc-quiet');
  select card::jsonb, tier into c, t from public.get_season_cards(array['sc-own']);
  assert c is not null, 'the quiet friend got no card';
  assert t = 'quiet', format('quiet friend got tier %s', t);
  foreach k in array array['milestones', 'intention', 'pastSeasons', 'milestonesDone', 'milestonesTotal', 'lifetimeDays'] loop
    assert not (c ? k), format('quiet card still carries %s', k);
  end loop;
  assert c->>'seasonName' = 'Spring build' and c->>'moodLine' = 'steady', 'quiet card lost the season or mood line';
  reset role;

  -- Open (default) friend: the whole card.
  perform public._test_as('sc-open');
  select card::jsonb, tier into c, t from public.get_season_cards(array['sc-own']);
  assert t = 'open', format('open friend got tier %s', t);
  assert c->>'intention' = 'Ship the app' and c ? 'milestones' and c ? 'pastSeasons'
     and (c->>'milestonesTotal')::int = 5 and (c->>'lifetimeDays')::int = 120, 'open card was trimmed';
  reset role;

  -- Anon cannot call it at all.
  perform public._test_as(null);
  begin
    perform public.get_season_cards(array['sc-own']);
    assert false, 'anon called get_season_cards';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

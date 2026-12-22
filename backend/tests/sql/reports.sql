-- Report anything (REQ-246, VISION.md §23): a person, proof, story, comment,
-- cheer or Golden Hour post can be reported with a reason and a note, and the
-- row is written with status open. The reporter reads their own reports and
-- nobody else's; they cannot file as someone else or file a report that is
-- already actioned; the reported person never sees it.
insert into public.profiles (id, name) values ('rp-a', 'Reporter'), ('rp-b', 'Reported'), ('rp-c', 'Bystander');
insert into public.friendships (user_a, user_b) values ('rp-a', 'rp-b');
insert into public.direct_messages (id, sender_id, recipient_id, kind, media_path, media_kind) values
  ('f1000000-0000-0000-0000-000000000001', 'rp-b', 'rp-a', 'proof', 'rp-b/proof.jpg', 'photo');
insert into public.story_posts (id, author_id, caption) values
  ('f2000000-0000-0000-0000-000000000001', 'rp-b', 'a story');
insert into public.story_comments (id, post_id, user_id, body) values
  ('f3000000-0000-0000-0000-000000000001', 'f2000000-0000-0000-0000-000000000001', 'rp-b', 'a comment');
insert into public.circles (id, owner_id, name) values ('f4000000-0000-0000-0000-000000000001', 'rp-b', 'Crew');
insert into public.circle_members (circle_id, user_id, role) values
  ('f4000000-0000-0000-0000-000000000001', 'rp-b', 'owner'), ('f4000000-0000-0000-0000-000000000001', 'rp-a', 'member')
  on conflict do nothing;
insert into public.golden_hour_settings (circle_id, enabled, mode, fire_minute, time_zone)
  select 'f4000000-0000-0000-0000-000000000001'::uuid, true, 'fixed',
         (extract(hour from t at time zone 'UTC') * 60 + extract(minute from t at time zone 'UTC'))::int, 'UTC'
  from (select now() - interval '2 minutes' as t) x;
insert into storage.objects (bucket_id, name, owner_id, metadata) values
  ('golden-hour', 'f4000000-0000-0000-0000-000000000001/' || to_char(now() at time zone 'UTC', 'YYYY-MM-DD') || '/rp-b-1.jpg', 'rp-b',
   '{"size": 1000, "mimetype": "image/jpeg"}');
insert into public.golden_hour_posts (id, circle_id, day, user_id, media_path)
  values ('f5000000-0000-0000-0000-000000000001', 'f4000000-0000-0000-0000-000000000001',
          (now() at time zone 'UTC')::date, 'rp-b',
          'f4000000-0000-0000-0000-000000000001/' || to_char(now() at time zone 'UTC', 'YYYY-MM-DD') || '/rp-b-1.jpg');

do $$
declare
  n int;
begin
  perform public._test_as('rp-a');

  -- A person.
  insert into public.reports (reporter_id, reported_user_id, reason, details)
    values ('rp-a', 'rp-b', 'Harassment or bullying', 'keeps messaging me');
  -- A proof.
  insert into public.reports (reporter_id, reported_user_id, message_id, reason)
    values ('rp-a', 'rp-b', 'f1000000-0000-0000-0000-000000000001', 'Spam');
  -- A story, and a comment on it.
  insert into public.reports (reporter_id, reported_user_id, story_post_id, reason, details)
    values ('rp-a', 'rp-b', 'f2000000-0000-0000-0000-000000000001', 'Inappropriate or explicit', 'not okay');
  insert into public.reports (reporter_id, reported_user_id, story_post_id, story_comment_id, reason)
    values ('rp-a', 'rp-b', 'f2000000-0000-0000-0000-000000000001', 'f3000000-0000-0000-0000-000000000001', 'Something else');
  -- A cheer (its text travels in the note), a Golden Hour post.
  insert into public.reports (reporter_id, reported_user_id, reason, details)
    values ('rp-a', 'rp-b', 'Impersonation', E'Cheer: "you are nothing"\n\nthis one hurt');
  insert into public.reports (reporter_id, reported_user_id, golden_hour_post_id, circle_id, reason, details)
    values ('rp-a', 'rp-b', 'f5000000-0000-0000-0000-000000000001', 'f4000000-0000-0000-0000-000000000001', 'Spam', 'off topic');

  select count(*) into n from public.reports;
  assert n = 6, format('the reporter sees %s of their 6 reports', n);
  assert (select count(*) from public.reports where status = 'open') = 6, 'a new report was not written with status open';
  assert (select details from public.reports where reason = 'Harassment or bullying') = 'keeps messaging me', 'the note was not kept';
  assert exists (select 1 from public.reports where golden_hour_post_id = 'f5000000-0000-0000-0000-000000000001'), 'the Golden Hour report lost its post';
  assert exists (select 1 from public.reports where story_comment_id = 'f3000000-0000-0000-0000-000000000001'), 'the comment report lost its comment';

  -- Not as someone else.
  begin
    insert into public.reports (reporter_id, reported_user_id, reason) values ('rp-c', 'rp-b', 'Spam');
    assert false, 'A filed a report as someone else';
  exception when insufficient_privilege then null;
  end;
  -- Not already reviewed: a reporter cannot mark their own report actioned.
  begin
    insert into public.reports (reporter_id, reported_user_id, reason, status) values ('rp-a', 'rp-b', 'Spam', 'actioned');
    assert false, 'A filed a report that was already actioned';
  exception when insufficient_privilege then null;
  end;
  -- And cannot rewrite or withdraw what they filed.
  update public.reports set status = 'dismissed' where reporter_id = 'rp-a';
  get diagnostics n = row_count; assert n = 0, 'A changed their own reports';
  delete from public.reports where reporter_id = 'rp-a';
  get diagnostics n = row_count; assert n = 0, 'A deleted their own reports';
  reset role;

  -- The reported person and a bystander cannot see any of it.
  perform public._test_as('rp-b');
  assert not exists (select 1 from public.reports), 'the reported person can read reports about them';
  reset role;
  perform public._test_as('rp-c');
  assert not exists (select 1 from public.reports), 'a bystander can read reports';
  reset role;
  perform public._test_as(null);
  begin
    perform count(*) from public.reports;
    assert (select count(*) from public.reports) = 0, 'anon read reports';
  exception when insufficient_privilege then null;
  end;
  reset role;

  assert (select count(*) from public.reports where status = 'open') = 6, 'a report left the open queue';
end $$;

-- mutes, notification_preferences and walkthrough_progress are own-row only (REQ-286).
insert into public.profiles (id, name) values ('user-a', 'A'), ('user-b', 'B'), ('user-c', 'C');
insert into public.mutes (muter_id, muted_id) values ('user-b', 'user-c');
insert into public.notification_preferences (user_id, disabled_kinds) values ('user-b', '{dm}');
insert into public.walkthrough_progress (user_id, seen_lessons) values ('user-b', '{intro}');
do $$
declare n int;
begin
  perform public._test_as('user-a');
  assert (select count(*) from public.mutes) = 0, 'A sees B''s mutes';
  assert (select count(*) from public.notification_preferences) = 0, 'A sees B''s notification prefs';
  assert (select count(*) from public.walkthrough_progress) = 0, 'A sees B''s walkthrough';

  update public.notification_preferences set disabled_kinds = '{}' where user_id = 'user-b';
  get diagnostics n = row_count; assert n = 0, 'A updated B''s prefs';
  update public.walkthrough_progress set tour_completed = true where user_id = 'user-b';
  get diagnostics n = row_count; assert n = 0, 'A updated B''s walkthrough';
  delete from public.mutes where muter_id = 'user-b';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s mute';

  begin
    insert into public.mutes (muter_id, muted_id) values ('user-b', 'user-a');
    assert false, 'A inserted a mute as B';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.notification_preferences (user_id) values ('user-c');
    assert false, 'A inserted prefs for C';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.walkthrough_progress (user_id) values ('user-c');
    assert false, 'A inserted walkthrough for C';
  exception when insufficient_privilege then null;
  end;

  -- Own rows work.
  insert into public.mutes (muter_id, muted_id) values ('user-a', 'user-b');
  insert into public.notification_preferences (user_id, disabled_kinds) values ('user-a', '{dm}');
  insert into public.walkthrough_progress (user_id) values ('user-a');
  assert (select count(*) from public.mutes) = 1, 'A cannot see own mute';
  assert (select count(*) from public.notification_preferences) = 1, 'A cannot see own prefs';
  assert (select count(*) from public.walkthrough_progress) = 1, 'A cannot see own walkthrough';
  reset role;
  assert (select disabled_kinds from public.notification_preferences where user_id = 'user-b') = '{dm}', 'B''s prefs changed';
  assert (select count(*) from public.mutes where muter_id = 'user-b') = 1, 'B''s mute changed';
end $$;

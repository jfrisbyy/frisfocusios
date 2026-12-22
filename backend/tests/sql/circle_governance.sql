-- Circle governance is synced and enforced (REQ-187, REQ-357, VISION §15).
-- The settings ("Members can propose tasks", visibility, join rule, blurb,
-- header photo, layers), the task-request queue and the chapter timeline live
-- in tables every member reads and only the owner or an admin writes. Roles
-- change by the owner only; only the owner deletes the circle.
insert into public.profiles (id, name) values
  ('own', 'Owner'), ('adm', 'Admin'), ('mem', 'Member'), ('m2', 'Member 2'), ('out', 'Outsider');
insert into public.circles (id, owner_id, name, type, timeframe_kind) values
  ('00000000-0000-0000-0000-0000000000f1', 'own', 'Pages', 'parallel', 'ongoing');
insert into public.circle_members (circle_id, user_id, role) values
  ('00000000-0000-0000-0000-0000000000f1', 'own', 'owner'),
  ('00000000-0000-0000-0000-0000000000f1', 'adm', 'admin'),
  ('00000000-0000-0000-0000-0000000000f1', 'mem', 'member'),
  ('00000000-0000-0000-0000-0000000000f1', 'm2', 'member');

do $$
declare
  c constant uuid := '00000000-0000-0000-0000-0000000000f1';
  n int;
  req uuid;
  ch uuid;
  who text;
begin
  -- Settings: a member and an outsider change nothing.
  foreach who in array array['mem', 'out'] loop
    perform public._test_as(who);
    update public.circles set members_can_propose = true where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s changed proposals', who);
    update public.circles set visibility = 'public', join_rule = 'approval' where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s changed visibility/join rule', who);
    update public.circles set description = 'hijacked' where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s changed the blurb', who);
    update public.circles set header_url = 'https://x/evil.jpg' where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s changed the header photo', who);
    update public.circles set type = 'hybrid' where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s added a layer', who);
    delete from public.circles where id = c;
    get diagnostics n = row_count; assert n = 0, format('%s deleted the circle', who);
    reset role;
  end loop;

  -- Owner and admin change settings.
  perform public._test_as('adm');
  update public.circles set visibility = 'public', join_rule = 'approval', description = 'Write daily',
    header_url = 'https://x/h.jpg' where id = c;
  get diagnostics n = row_count; assert n = 1, 'admin could not change sharing or header';
  update public.circles set type = 'hybrid', collective_unit = 'pages', collective_target = 300 where id = c;
  get diagnostics n = row_count; assert n = 1, 'admin could not add a layer';
  -- An admin can't delete the circle.
  delete from public.circles where id = c;
  get diagnostics n = row_count; assert n = 0, 'admin deleted the circle';
  reset role;
  perform public._test_as('own');
  update public.circles set members_can_propose = true, type = 'collective' where id = c;
  get diagnostics n = row_count; assert n = 1, 'owner could not change proposals or set aside a layer';
  reset role;

  -- Roles: only the owner promotes and demotes.
  foreach who in array array['adm', 'mem'] loop
    perform public._test_as(who);
    update public.circle_members set role = 'admin' where circle_id = c and user_id = 'm2';
    get diagnostics n = row_count; assert n = 0, format('%s promoted a member', who);
    update public.circle_members set role = 'member' where circle_id = c and user_id = 'adm';
    get diagnostics n = row_count; assert n = 0, format('%s demoted an admin', who);
    reset role;
  end loop;
  perform public._test_as('own');
  update public.circle_members set role = 'admin' where circle_id = c and user_id = 'm2';
  get diagnostics n = row_count; assert n = 1, 'owner could not promote';
  update public.circle_members set role = 'member' where circle_id = c and user_id = 'm2';
  get diagnostics n = row_count; assert n = 1, 'owner could not demote';
  reset role;

  -- Every member reads the same settings.
  perform public._test_as('mem');
  assert (select members_can_propose and visibility = 'public' and join_rule = 'approval'
            and description = 'Write daily' and header_url = 'https://x/h.jpg' and type = 'collective'
          from public.circles where id = c), 'member does not see the synced settings';
  reset role;

  -- Task requests: a member proposes while proposals are on; only owner/admin answer.
  perform public._test_as('mem');
  insert into public.circle_task_requests (circle_id, requester_id, title) values (c, 'mem', 'Stretch') returning id into req;
  begin
    insert into public.circle_task_requests (circle_id, requester_id, title, status) values (c, 'mem', 'Sneak', 'approved');
    assert false, 'member filed an already-approved request';
  exception when insufficient_privilege then null;
  end;
  update public.circle_task_requests set status = 'approved' where id = req;
  get diagnostics n = row_count; assert n = 0, 'member approved their own request';
  reset role;
  perform public._test_as('out');
  begin
    insert into public.circle_task_requests (circle_id, requester_id, title) values (c, 'out', 'Spam');
    assert false, 'outsider proposed a task';
  exception when insufficient_privilege then null;
  end;
  select count(*) into n from public.circle_task_requests; assert n = 0, 'outsider read task requests';
  reset role;
  perform public._test_as('m2');
  assert (select count(*) from public.circle_task_requests where circle_id = c) = 1, 'member cannot see the queue';
  reset role;
  perform public._test_as('adm');
  update public.circle_task_requests set status = 'approved', responded_at = now() where id = req;
  get diagnostics n = row_count; assert n = 1, 'admin could not approve';
  reset role;
  -- With proposals off, a member can't propose.
  perform public._test_as('own');
  update public.circles set members_can_propose = false where id = c;
  reset role;
  perform public._test_as('mem');
  begin
    insert into public.circle_task_requests (circle_id, requester_id, title) values (c, 'mem', 'Again');
    assert false, 'member proposed while proposals are off';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Chapters: owner/admin record and close; members read; nobody deletes.
  perform public._test_as('mem');
  begin
    insert into public.circle_chapters (circle_id, layers, title) values (c, '{sharedList}', 'Fake');
    assert false, 'member recorded a chapter';
  exception when insufficient_privilege then null;
  end;
  reset role;
  perform public._test_as('own');
  insert into public.circle_chapters (circle_id, layers, title, actor_id) values (c, '{sharedList}', 'Shared list', 'own') returning id into ch;
  update public.circle_chapters set ended_at = now(), outcome = 'set_aside' where id = ch;
  get diagnostics n = row_count; assert n = 1, 'owner could not close a chapter';
  delete from public.circle_chapters where id = ch;
  get diagnostics n = row_count; assert n = 0, 'a chapter was deleted';
  reset role;
  perform public._test_as('mem');
  assert (select outcome from public.circle_chapters where id = ch) = 'set_aside', 'member cannot read the chapter';
  update public.circle_chapters set outcome = 'completed' where id = ch;
  get diagnostics n = row_count; assert n = 0, 'member rewrote a chapter';
  reset role;
  perform public._test_as('out');
  assert (select count(*) from public.circle_chapters) = 0, 'outsider read chapters';
  reset role;

  -- Only the owner deletes the circle.
  perform public._test_as('own');
  delete from public.circles where id = c;
  get diagnostics n = row_count; assert n = 1, 'owner could not delete the circle';
  reset role;
end $$;

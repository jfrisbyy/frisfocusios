-- Contacts match on hashes only (REQ-159, VISION.md §13 decision).
-- The phone sends sha256(lower(trim(email))) and hashed phone numbers;
-- match_contact_hashes finds ok by either, never the test or blocked one.
insert into public.profiles (id, name, email, is_test) values
  ('h-me', 'Me', 'me@ch.test', false),
  ('h-ok', 'Okay', 'Ok@Ch.test', false),
  ('h-tst', 'Test', 'tst@ch.test', true),
  ('h-blk', 'Blocked', 'blk@ch.test', false),
  ('h-ph', 'Phone', null, false);
insert into public.blocks (blocker_id, blocked_id) values ('h-blk', 'h-me');
insert into public.contact_keys (user_id, phone_hash) values ('h-ph', 'phonehash-1');

do $$
declare
  ids text[];
  hashes text[] := array[
    encode(sha256(convert_to('ok@ch.test', 'UTF8')), 'hex'),
    encode(sha256(convert_to('tst@ch.test', 'UTF8')), 'hex'),
    encode(sha256(convert_to('blk@ch.test', 'UTF8')), 'hex')];
begin
  assert public.email_hash('  Ok@Ch.TEST ') = hashes[1], 'email_hash does not trim and lower-case';
  perform public._test_as('h-me');
  select array_agg(profile_id order by profile_id) into ids from public.match_contact_hashes(hashes, array['phonehash-1']);
  assert ids = array['h-ok', 'h-ph'], format('match_contact_hashes returned %s', ids);
  assert not exists (select 1 from public.match_contact_hashes(array['ok@ch.test'], null)),
    'a plain email matched';
  reset role;
  assert not has_function_privilege('anon', 'public.match_contact_hashes(text[], text[])', 'execute'),
    'anon can call match_contact_hashes';
end $$;

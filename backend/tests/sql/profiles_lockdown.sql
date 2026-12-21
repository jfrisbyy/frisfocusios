-- profiles: anon reads nothing; signed-in users read public columns only (REQ-171).
insert into public.profiles (id, name, email, season_card, is_test)
  values ('user-a', 'A', 'a@example.com', '{}', false), ('user-b', 'B', 'b@example.com', '{}', false);
do $$
declare c text;
begin
  foreach c in array array['email', 'season_card', 'is_test'] loop
    assert not has_column_privilege('authenticated', 'public.profiles', c, 'select'), format('authenticated can read profiles.%s', c);
    assert not has_column_privilege('anon', 'public.profiles', c, 'select'), format('anon can read profiles.%s', c);
  end loop;
  foreach c in array array['id', 'name', 'username', 'avatar_url', 'bio', 'header_url'] loop
    assert has_column_privilege('authenticated', 'public.profiles', c, 'select'), format('authenticated cannot read profiles.%s', c);
  end loop;
  assert not has_table_privilege('anon', 'public.profiles', 'select')
     and not exists (select 1 from information_schema.column_privileges
                     where table_schema = 'public' and table_name = 'profiles' and grantee = 'anon' and privilege_type = 'SELECT'),
    'anon has select on profiles';

  perform public._test_as(null);
  begin
    perform 1 from public.profiles;
    assert false, 'anon read profiles';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as('user-a');
  assert (select count(*) from (select id, name from public.profiles) s) >= 1, 'signed-in user reads no profiles';
  begin
    perform email from public.profiles where id = 'user-b';
    assert false, 'user-a read user-b''s email';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;
-- Test accounts never surface to others, but their owner still sees their own row.
insert into public.profiles (id, name, is_test) values ('tester', 'T', true);
do $$
begin
  perform public._test_as('user-a');
  assert not exists (select 1 from public.profiles where id = 'tester'), 'a test account is visible';
  reset role;
  perform public._test_as('tester');
  assert exists (select 1 from public.profiles where id = 'tester'), 'a test account cannot see itself';
  reset role;
end $$;

-- The age-check-passed flag (REQ-022, VISION §2.3): stored on the person's
-- own profile, writable only by them, readable by no one else. Only the
-- outcome is kept; there is no birth date column anywhere.
insert into public.profiles (id, name, username) values ('ag-a', 'A', 'aga'), ('ag-b', 'B', 'agb');

do $$
begin
  -- The column exists, defaults to not passed, and no date lives beside it.
  assert exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles' and column_name = 'age_check_passed'
                   and data_type = 'boolean'), 'profiles.age_check_passed is missing';
  assert (select age_check_passed from public.profiles where id = 'ag-a') = false, 'the flag does not default to false';
  assert not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'profiles'
                       and (column_name ilike '%birth%' or column_name ilike '%dob%')), 'profiles stores a birth date';

  -- No one reads the column directly: not signed-in users, not anon.
  assert not has_column_privilege('authenticated', 'public.profiles', 'age_check_passed', 'select'),
    'authenticated can read profiles.age_check_passed';
  assert not has_column_privilege('anon', 'public.profiles', 'age_check_passed', 'select'),
    'anon can read profiles.age_check_passed';

  -- The two entry points are for signed-in callers only.
  assert not has_function_privilege('anon', 'public.my_age_check_passed()', 'execute'), 'anon can read a flag';
  assert not has_function_privilege('anon', 'public.record_age_check_passed()', 'execute'), 'anon can write a flag';
  assert has_function_privilege('authenticated', 'public.my_age_check_passed()', 'execute'), 'authenticated cannot read own flag';
  assert has_function_privilege('authenticated', 'public.record_age_check_passed()', 'execute'), 'authenticated cannot record own flag';
end $$;

-- A passes: only A's row changes, and A reads it back.
do $$
begin
  perform public._test_as('ag-a');
  assert public.my_age_check_passed() = false, 'A reads a pass before passing';
  perform public.record_age_check_passed();
  assert public.my_age_check_passed() = true, 'A cannot read back their own pass';
  begin
    perform age_check_passed from public.profiles where id = 'ag-a';
    assert false, 'A read the column directly';
  exception when insufficient_privilege then null;
  end;
  reset role;
  assert (select age_check_passed from public.profiles where id = 'ag-a') = true, 'A''s pass was not stored';
  assert (select age_check_passed from public.profiles where id = 'ag-b') = false, 'A''s pass landed on B';
end $$;

-- B can neither read A's flag nor write it.
do $$
declare n int;
begin
  perform public._test_as('ag-b');
  assert public.my_age_check_passed() = false, 'B sees A''s pass as their own';
  begin
    perform age_check_passed from public.profiles where id = 'ag-a';
    assert false, 'B read A''s flag';
  exception when insufficient_privilege then null;
  end;
  update public.profiles set age_check_passed = false where id = 'ag-a';
  get diagnostics n = row_count;
  assert n = 0, 'B rewrote A''s flag';
  reset role;
  assert (select age_check_passed from public.profiles where id = 'ag-a') = true, 'A''s flag changed under B';
end $$;

-- Anon gets nothing.
do $$
begin
  perform public._test_as(null);
  begin
    perform public.my_age_check_passed();
    assert false, 'anon read a flag';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_age_check_passed();
    assert false, 'anon wrote a flag';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

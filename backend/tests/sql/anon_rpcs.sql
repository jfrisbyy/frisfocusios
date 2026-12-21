-- Entry-point RPCs refuse the anon role (REQ-283).
do $$
declare f text;
begin
  foreach f in array array[
    'search_people(text)', 'match_contacts(text[], text[])', 'match_contact_keys(text[], text[])',
    'discover_public_circles(text)', 'get_season_cards(text[])', 'is_muted(text)']
  loop
    assert to_regprocedure('public.' || f) is not null, format('%s is missing', f);
    assert not has_function_privilege('anon', 'public.' || f, 'execute'), format('anon can execute %s', f);
    assert has_function_privilege('authenticated', 'public.' || f, 'execute'), format('authenticated cannot execute %s', f);
  end loop;
end $$;
-- And a real call as anon is refused.
do $$
begin
  perform public._test_as(null);
  begin
    perform public.search_people('a');
    assert false, 'anon called search_people';
  exception when insufficient_privilege then null;
  end;
  reset role;
end $$;

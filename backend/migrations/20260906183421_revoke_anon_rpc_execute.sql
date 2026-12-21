do $$
declare
  fn text;
begin
  foreach fn in array array[
    'public.search_people(text)',
    'public.match_contacts(text[], text[])',
    'public.match_contact_keys(text[], text[])',
    'public.discover_public_circles(text)',
    'public.get_season_cards(text[])',
    'public.is_muted(text)'
  ]
  loop
    execute format('revoke execute on function %s from public', fn);
    execute format('revoke execute on function %s from anon', fn);
    execute format('grant execute on function %s to authenticated', fn);
  end loop;
end $$;
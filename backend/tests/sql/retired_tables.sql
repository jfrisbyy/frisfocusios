-- Tables of retired features are dropped by a migration.
do $$
begin
  assert to_regclass('public.test_engine_state') is null, 'test_engine_state still exists';
end $$;

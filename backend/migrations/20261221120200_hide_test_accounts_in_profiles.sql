-- Test accounts are hidden by the database, not by each client query
-- (VISION.md: profiles lockdown, REQ-171 and REQ-166). The read policy now
-- skips test accounts (except your own row), and is_test is no longer
-- readable by signed-in users, like email and season_card.
-- Ship order: the app build that stops filtering on is_test must be out
-- before this is applied, because a query naming a revoked column fails.
drop policy if exists "Signed-in members read profiles" on public.profiles;
create policy "Signed-in members read profiles"
  on public.profiles
  for select
  using (public.user_id() is not null and (coalesce(is_test, false) = false or id = public.user_id()));

revoke select (is_test) on public.profiles from authenticated;

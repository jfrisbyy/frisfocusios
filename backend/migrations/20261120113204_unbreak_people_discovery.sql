-- Rationale: backend/migrations/20261120000115_unbreak_people_discovery.sql
grant select (is_test) on public.profiles to authenticated;
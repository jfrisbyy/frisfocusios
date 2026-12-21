-- prune_ai_usage keeps 3 days of AI usage and is scheduled daily (REQ-280).
insert into public.profiles (id, name) values ('u', 'U');
insert into public.ai_usage (user_id, fn, created_at) values
  ('u', 'todays-read', now() - interval '4 days'),
  ('u', 'todays-read', now() - interval '3 days 1 minute'),
  ('u', 'todays-read', now() - interval '2 days'),
  ('u', 'todays-read', now());
select public.prune_ai_usage();
do $$
begin
  assert (select count(*) from public.ai_usage) = 2, format('expected 2 rows left, got %s', (select count(*) from public.ai_usage));
  assert (select min(created_at) from public.ai_usage) > now() - interval '3 days', 'a row older than 3 days survived';
  assert exists (select 1 from cron.job where command like '%prune_ai_usage%' and schedule = '23 3 * * *'), 'prune is not scheduled daily';
  assert not has_function_privilege('authenticated', 'public.prune_ai_usage()', 'execute'), 'clients can prune';
end $$;
-- Without pg_cron the scheduling migration is skipped, not an error.
drop extension pg_cron cascade;
\i backend/migrations/20261221120100_schedule_ai_usage_prune.sql
do $$ begin assert to_regnamespace('cron') is null, 'cron came back'; end $$;

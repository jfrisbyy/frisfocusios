-- Prune the AI usage ledger daily (VISION.md: prune via pg_cron). Rows older
-- than 3 days are past the widest quota window. Where pg_cron is not
-- installed (some local databases), the schedule step is skipped.
do $do$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ai-usage-prune-daily', '23 3 * * *', $cron$select public.prune_ai_usage()$cron$);
  else
    raise notice 'pg_cron not installed: ai usage prune not scheduled';
  end if;
end
$do$;

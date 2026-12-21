-- Rationale: backend/migrations/20261120000113_schedule_media_sweeps.sql
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net;
create or replace function public.run_media_sweep(p_function text)
returns void
language plpgsql
set search_path to 'public'
as $function$
declare
  v_url text;
  v_secret text;
begin
  if p_function not in ('stories-sweep', 'golden-hour-sweep') then
    raise exception 'run_media_sweep: unknown function %', p_function;
  end if;
  select s.decrypted_secret into v_url
    from vault.decrypted_secrets s
   where s.name = 'project_url'
   limit 1;
  select s.decrypted_secret into v_secret
    from vault.decrypted_secrets s
   where s.name = 'sweep_secret'
   limit 1;
  if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
    raise notice 'run_media_sweep(%): vault secrets project_url / sweep_secret are not set; skipping', p_function;
    return;
  end if;
  perform net.http_post(
    url := rtrim(v_url, '/') || '/functions/v1/' || p_function,
    body := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-sweep-secret', v_secret
    ),
    timeout_milliseconds := 30000
  );
end;
$function$;
revoke execute on function public.run_media_sweep(text) from public;
revoke execute on function public.run_media_sweep(text) from anon;
revoke execute on function public.run_media_sweep(text) from authenticated;
select cron.schedule(
  'stories-sweep-hourly',
  '7 * * * *',
  $cron$select public.run_media_sweep('stories-sweep')$cron$
);
select cron.schedule(
  'golden-hour-sweep-quarter-hourly',
  '3,18,33,48 * * * *',
  $cron$select public.run_media_sweep('golden-hour-sweep')$cron$
);
select cron.schedule(
  'cron-run-history-trim',
  '41 4 * * *',
  $cron$delete from cron.job_run_details where end_time < now() - interval '7 days'$cron$
);
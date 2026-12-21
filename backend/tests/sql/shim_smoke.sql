-- The test shim provides what the live migrations expect from Supabase.
do $$
begin
  assert (select count(*) from pg_roles where rolname in ('anon','authenticated','service_role')) = 3, 'roles';
  assert (select rolbypassrls from pg_roles where rolname = 'service_role'), 'service_role bypasses RLS';
  assert exists (select 1 from pg_publication where pubname = 'supabase_realtime'), 'realtime publication';
  assert (select count(*) from pg_extension where extname in ('pg_cron','pg_net')) = 2, 'cron and net extensions';
  assert storage.foldername('u1/sub/pic.jpg') = array['u1','sub'], 'foldername';
  assert storage.filename('u1/sub/pic.jpg') = 'pic.jpg', 'filename';
  assert to_regclass('storage.objects') is not null and to_regclass('storage.buckets') is not null, 'storage tables';
  assert to_regclass('vault.decrypted_secrets') is not null, 'vault view';
  assert cron.schedule('t', '* * * * *', 'select 1') > 0, 'cron.schedule records a job';
  assert net.http_post(url := 'https://example.invalid', body := '{}'::jsonb) > 0, 'net.http_post queues';
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-000000000001"}', true);
  assert auth.uid() = '00000000-0000-0000-0000-000000000001'::uuid, 'auth.uid from claims';
  assert auth.jwt() ->> 'sub' = '00000000-0000-0000-0000-000000000001', 'auth.jwt';
end $$;

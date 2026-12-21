-- DRIFT (repo only, not in the live migration ledger).
-- The live project has the proof-library bucket and these three storage
-- policies for it, but the live 20260906232954_proof_library migration
-- creates neither: they were added outside the migration history. Recreated
-- from the live definitions read on 2026-12-21.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('proof-library', 'proof-library', false, 209715200, array['image/*', 'video/*'])
  on conflict (id) do nothing;
create policy "Own library media read" on storage.objects for select
  using ((bucket_id = 'proof-library'::text) AND ((storage.foldername(name))[1] = user_id()));
create policy "Own library media write" on storage.objects for insert
  with check ((bucket_id = 'proof-library'::text) AND ((storage.foldername(name))[1] = user_id()));
create policy "Own library media delete" on storage.objects for delete
  using ((bucket_id = 'proof-library'::text) AND ((storage.foldername(name))[1] = user_id()));

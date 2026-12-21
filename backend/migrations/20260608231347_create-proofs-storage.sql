INSERT INTO storage.buckets (id, name, public)
VALUES ('proofs', 'proofs', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Proof participants can read" ON storage.objects;
CREATE POLICY "Proof participants can read"
  ON storage.objects FOR SELECT
  USING (
    bucket_id = 'proofs'
    AND (
      (storage.foldername(name))[1] = public.user_id()
      OR (storage.foldername(name))[2] = public.user_id()
    )
  );

DROP POLICY IF EXISTS "Proof participants can upload" ON storage.objects;
CREATE POLICY "Proof participants can upload"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'proofs'
    AND (
      (storage.foldername(name))[1] = public.user_id()
      OR (storage.foldername(name))[2] = public.user_id()
    )
  );

DROP POLICY IF EXISTS "Proof participants can delete" ON storage.objects;
CREATE POLICY "Proof participants can delete"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'proofs'
    AND (
      (storage.foldername(name))[1] = public.user_id()
      OR (storage.foldername(name))[2] = public.user_id()
    )
  );
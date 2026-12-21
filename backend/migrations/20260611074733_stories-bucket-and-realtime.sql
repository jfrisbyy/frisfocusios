INSERT INTO storage.buckets (id, name, public)
VALUES ('stories', 'stories', false)
ON CONFLICT (id) DO NOTHING;

DO $$
BEGIN
  BEGIN
    CREATE POLICY "Users upload own story media" ON storage.objects FOR INSERT TO authenticated
      WITH CHECK (bucket_id = 'stories' AND (storage.foldername(name))[1] = user_id());
  EXCEPTION WHEN duplicate_object THEN NULL;
  END;
  BEGIN
    CREATE POLICY "Authenticated read story media" ON storage.objects FOR SELECT TO authenticated
      USING (bucket_id = 'stories');
  EXCEPTION WHEN duplicate_object THEN NULL;
  END;
  BEGIN
    CREATE POLICY "Users delete own story media" ON storage.objects FOR DELETE TO authenticated
      USING (bucket_id = 'stories' AND (storage.foldername(name))[1] = user_id());
  EXCEPTION WHEN duplicate_object THEN NULL;
  END;
END $$;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['story_posts','story_likes','story_comments','cheers','pacts','pact_tasks','pact_completions','focus_blocks','focus_participants']
  LOOP
    BEGIN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE %I', t);
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END LOOP;
END $$;
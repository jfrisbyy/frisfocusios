CREATE TABLE IF NOT EXISTS direct_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  recipient_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  kind text NOT NULL DEFAULT 'note' CHECK (kind IN ('note','proof')),
  body text,
  media_path text,
  media_kind text CHECK (media_kind IS NULL OR media_kind IN ('photo','video')),
  media_duration double precision,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  watched_at timestamptz,
  CONSTRAINT direct_messages_not_self CHECK (sender_id <> recipient_id),
  CONSTRAINT direct_messages_payload CHECK (
    (kind = 'proof' AND media_path IS NOT NULL)
    OR (kind = 'note' AND body IS NOT NULL AND length(btrim(body)) > 0)
  )
);

ALTER TABLE direct_messages ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS direct_messages_sender_idx ON direct_messages (sender_id, created_at DESC);
CREATE INDEX IF NOT EXISTS direct_messages_recipient_idx ON direct_messages (recipient_id, created_at DESC);

DROP POLICY IF EXISTS "Participants can read messages" ON direct_messages;
CREATE POLICY "Participants can read messages"
  ON direct_messages FOR SELECT
  USING (sender_id = user_id() OR recipient_id = user_id());

DROP POLICY IF EXISTS "Sender can insert messages" ON direct_messages;
CREATE POLICY "Sender can insert messages"
  ON direct_messages FOR INSERT
  WITH CHECK (sender_id = user_id());

DROP POLICY IF EXISTS "Recipient can update messages" ON direct_messages;
CREATE POLICY "Recipient can update messages"
  ON direct_messages FOR UPDATE
  USING (recipient_id = user_id())
  WITH CHECK (recipient_id = user_id());

DROP POLICY IF EXISTS "Sender can delete messages" ON direct_messages;
CREATE POLICY "Sender can delete messages"
  ON direct_messages FOR DELETE
  USING (sender_id = user_id());

ALTER TABLE direct_messages REPLICA IDENTITY FULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'direct_messages'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE direct_messages;
  END IF;
END $$;
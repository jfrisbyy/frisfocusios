CREATE TABLE IF NOT EXISTS device_tokens (
  token text PRIMARY KEY,
  user_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  platform text NOT NULL DEFAULT 'ios',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE device_tokens ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS device_tokens_user_idx ON device_tokens(user_id);

DROP POLICY IF EXISTS "Users read own device tokens" ON device_tokens;
CREATE POLICY "Users read own device tokens"
  ON device_tokens FOR SELECT
  USING (user_id = user_id());

DROP POLICY IF EXISTS "Users insert own device tokens" ON device_tokens;
CREATE POLICY "Users insert own device tokens"
  ON device_tokens FOR INSERT
  WITH CHECK (user_id = user_id());

DROP POLICY IF EXISTS "Users update own device tokens" ON device_tokens;
CREATE POLICY "Users update own device tokens"
  ON device_tokens FOR UPDATE
  USING (user_id = user_id())
  WITH CHECK (user_id = user_id());

DROP POLICY IF EXISTS "Users delete own device tokens" ON device_tokens;
CREATE POLICY "Users delete own device tokens"
  ON device_tokens FOR DELETE
  USING (user_id = user_id());
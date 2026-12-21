ALTER TABLE profiles ADD COLUMN IF NOT EXISTS is_test boolean NOT NULL DEFAULT false;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS bio text;

CREATE TABLE IF NOT EXISTS test_engine_state (
  id text PRIMARY KEY,
  last_run_at timestamptz,
  data jsonb NOT NULL DEFAULT '{}'::jsonb
);
ALTER TABLE test_engine_state ENABLE ROW LEVEL SECURITY;
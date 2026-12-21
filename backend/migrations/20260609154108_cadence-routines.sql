-- Cadence's bounded namespace: the routine list FrisFocus reads for the link picker.
-- Not interleaved with FrisFocus business tables; keyed only to the shared identity (profiles).
CREATE TABLE IF NOT EXISTS cadence_routines (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  name text NOT NULL,
  kind text,
  step_count integer NOT NULL DEFAULT 0,
  est_minutes integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_cadence_routines_account ON cadence_routines (account_id);

ALTER TABLE cadence_routines ENABLE ROW LEVEL SECURITY;

-- Owner-only. Cadence writes its routines; FrisFocus reads the SAME account's routines for the
-- link picker (both apps authenticate as the one Esengo identity, so user_id() = account_id).
DROP POLICY IF EXISTS "Read own routines" ON cadence_routines;
CREATE POLICY "Read own routines"
  ON cadence_routines FOR SELECT
  USING (user_id() = account_id);

DROP POLICY IF EXISTS "Insert own routines" ON cadence_routines;
CREATE POLICY "Insert own routines"
  ON cadence_routines FOR INSERT
  WITH CHECK (user_id() = account_id);

DROP POLICY IF EXISTS "Update own routines" ON cadence_routines;
CREATE POLICY "Update own routines"
  ON cadence_routines FOR UPDATE
  USING (user_id() = account_id)
  WITH CHECK (user_id() = account_id);

DROP POLICY IF EXISTS "Delete own routines" ON cadence_routines;
CREATE POLICY "Delete own routines"
  ON cadence_routines FOR DELETE
  USING (user_id() = account_id);
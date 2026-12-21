-- The single seam between the two apps: Cadence writes summary outcomes; FrisFocus reads them
-- idempotently, scores only verified ones, and marks them consumed. Append-only audit trail.
CREATE TABLE IF NOT EXISTS cadence_outcome_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  source_app text NOT NULL DEFAULT 'cadence',
  event_type text NOT NULL CHECK (event_type IN ('routine_completed', 'sleep_summary', 'focus_block', 'wind_down_timing')),
  routine_id uuid REFERENCES cadence_routines(id) ON DELETE SET NULL,
  occurred_at timestamptz NOT NULL DEFAULT now(),
  verified boolean NOT NULL DEFAULT false,
  metrics jsonb NOT NULL DEFAULT '{}'::jsonb,
  consumed_by_frisfocus boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Drives FrisFocus's idempotent poll: unconsumed events for an account, oldest first.
CREATE INDEX IF NOT EXISTS idx_cadence_outcome_events_unconsumed
  ON cadence_outcome_events (account_id, consumed_by_frisfocus, occurred_at);

ALTER TABLE cadence_outcome_events ENABLE ROW LEVEL SECURITY;

-- FrisFocus reads the same account's events to score them.
DROP POLICY IF EXISTS "Read own outcome events" ON cadence_outcome_events;
CREATE POLICY "Read own outcome events"
  ON cadence_outcome_events FOR SELECT
  USING (user_id() = account_id);

-- Cadence writes its own outcome events.
DROP POLICY IF EXISTS "Insert own outcome events" ON cadence_outcome_events;
CREATE POLICY "Insert own outcome events"
  ON cadence_outcome_events FOR INSERT
  WITH CHECK (user_id() = account_id);

-- FrisFocus marks events consumed (idempotency guard against double-scoring). No DELETE policy:
-- events persist as an honest record, including verified:false ones that are never scored.
DROP POLICY IF EXISTS "Update own outcome events" ON cadence_outcome_events;
CREATE POLICY "Update own outcome events"
  ON cadence_outcome_events FOR UPDATE
  USING (user_id() = account_id)
  WITH CHECK (user_id() = account_id);
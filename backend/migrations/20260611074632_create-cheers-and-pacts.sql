CREATE TABLE IF NOT EXISTS cheers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id text NOT NULL REFERENCES profiles(id),
  recipient_id text NOT NULL REFERENCES profiles(id),
  message text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  dismissed_at timestamptz
);
CREATE INDEX IF NOT EXISTS cheers_recipient_idx ON cheers (recipient_id, created_at DESC);
ALTER TABLE cheers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants read cheers" ON cheers FOR SELECT
  USING (sender_id = user_id() OR recipient_id = user_id());
CREATE POLICY "Send cheers as myself" ON cheers FOR INSERT
  WITH CHECK (sender_id = user_id() AND NOT is_blocked(recipient_id));
CREATE POLICY "Recipient updates cheer state" ON cheers FOR UPDATE
  USING (recipient_id = user_id())
  WITH CHECK (recipient_id = user_id());

CREATE TABLE IF NOT EXISTS pacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  proposer_id text NOT NULL REFERENCES profiles(id),
  partner_id text NOT NULL REFERENCES profiles(id),
  duration_days integer NOT NULL DEFAULT 7,
  status text NOT NULL DEFAULT 'pending',
  start_date date,
  end_date date,
  created_at timestamptz NOT NULL DEFAULT now(),
  responded_at timestamptz
);
CREATE INDEX IF NOT EXISTS pacts_proposer_idx ON pacts (proposer_id);
CREATE INDEX IF NOT EXISTS pacts_partner_idx ON pacts (partner_id);
ALTER TABLE pacts ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_pact_member(p_pact_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM pacts p
    WHERE p.id = p_pact_id
      AND (p.proposer_id = user_id() OR p.partner_id = user_id())
  );
$$;

CREATE POLICY "Participants read pacts" ON pacts FOR SELECT
  USING (proposer_id = user_id() OR partner_id = user_id());
CREATE POLICY "Propose pacts as myself" ON pacts FOR INSERT
  WITH CHECK (proposer_id = user_id() AND are_friends(partner_id) AND NOT is_blocked(partner_id));
CREATE POLICY "Participants update pacts" ON pacts FOR UPDATE
  USING (proposer_id = user_id() OR partner_id = user_id())
  WITH CHECK (proposer_id = user_id() OR partner_id = user_id());
CREATE POLICY "Participants delete pacts" ON pacts FOR DELETE
  USING (proposer_id = user_id() OR partner_id = user_id());

CREATE TABLE IF NOT EXISTS pact_tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pact_id uuid NOT NULL REFERENCES pacts(id) ON DELETE CASCADE,
  title text NOT NULL,
  position integer NOT NULL DEFAULT 0
);
ALTER TABLE pact_tasks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants read pact tasks" ON pact_tasks FOR SELECT
  USING (is_pact_member(pact_id));
CREATE POLICY "Proposer creates pact tasks" ON pact_tasks FOR INSERT
  WITH CHECK (EXISTS (SELECT 1 FROM pacts p WHERE p.id = pact_id AND p.proposer_id = user_id()));
CREATE POLICY "Proposer deletes pact tasks" ON pact_tasks FOR DELETE
  USING (EXISTS (SELECT 1 FROM pacts p WHERE p.id = pact_id AND p.proposer_id = user_id()));

CREATE TABLE IF NOT EXISTS pact_completions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pact_id uuid NOT NULL REFERENCES pacts(id) ON DELETE CASCADE,
  task_id uuid NOT NULL,
  user_id text NOT NULL REFERENCES profiles(id),
  completed_on date NOT NULL DEFAULT CURRENT_DATE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (pact_id, task_id, user_id, completed_on)
);
ALTER TABLE pact_completions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Participants read pact completions" ON pact_completions FOR SELECT
  USING (is_pact_member(pact_id));
CREATE POLICY "Log own pact completions" ON pact_completions FOR INSERT
  WITH CHECK (user_id = user_id() AND is_pact_member(pact_id));
CREATE POLICY "Remove own pact completions" ON pact_completions FOR DELETE
  USING (user_id = user_id());
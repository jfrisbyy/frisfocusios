ALTER TABLE circles ADD COLUMN IF NOT EXISTS visibility text NOT NULL DEFAULT 'private';
ALTER TABLE circles ADD COLUMN IF NOT EXISTS join_rule text NOT NULL DEFAULT 'open';
ALTER TABLE circles ADD COLUMN IF NOT EXISTS description text;

-- Anyone signed in can read the headline row of a public circle
DROP POLICY IF EXISTS "Anyone can read public circles" ON circles;
CREATE POLICY "Anyone can read public circles" ON circles
  FOR SELECT USING (visibility = 'public');

-- Self-join an open public circle (no invite needed)
DROP POLICY IF EXISTS "Join an open public circle" ON circle_members;
CREATE POLICY "Join an open public circle" ON circle_members
  FOR INSERT WITH CHECK (
    user_id = user_id()
    AND EXISTS (
      SELECT 1 FROM circles c
      WHERE c.id = circle_members.circle_id
        AND c.visibility = 'public'
        AND c.join_rule = 'open'
    )
  );
CREATE TABLE IF NOT EXISTS focus_blocks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  host_id text NOT NULL REFERENCES profiles(id),
  label text,
  planned_minutes integer NOT NULL DEFAULT 25,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz
);
ALTER TABLE focus_blocks ENABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS focus_participants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  block_id uuid NOT NULL REFERENCES focus_blocks(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES profiles(id),
  state text NOT NULL DEFAULT 'invited',
  leaf_tier text NOT NULL DEFAULT 'full',
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (block_id, user_id)
);
ALTER TABLE focus_participants ENABLE ROW LEVEL SECURITY;
CREATE INDEX IF NOT EXISTS focus_participants_block_idx ON focus_participants (block_id);
CREATE INDEX IF NOT EXISTS focus_participants_user_idx ON focus_participants (user_id);

CREATE OR REPLACE FUNCTION public.in_focus_block(p_block_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM focus_blocks b WHERE b.id = p_block_id AND b.host_id = user_id()
  ) OR EXISTS (
    SELECT 1 FROM focus_participants fp WHERE fp.block_id = p_block_id AND fp.user_id = user_id()
  );
$$;

CREATE POLICY "Host or participant reads block" ON focus_blocks FOR SELECT
  USING (host_id = user_id() OR in_focus_block(id));
CREATE POLICY "Host creates blocks" ON focus_blocks FOR INSERT
  WITH CHECK (host_id = user_id());
CREATE POLICY "Host updates block" ON focus_blocks FOR UPDATE
  USING (host_id = user_id())
  WITH CHECK (host_id = user_id());

CREATE POLICY "Block members read participants" ON focus_participants FOR SELECT
  USING (in_focus_block(block_id));
CREATE POLICY "Host invites participants" ON focus_participants FOR INSERT
  WITH CHECK (EXISTS (SELECT 1 FROM focus_blocks b WHERE b.id = block_id AND b.host_id = user_id()));
CREATE POLICY "Join a friend's live block" ON focus_participants FOR INSERT
  WITH CHECK (
    user_id = user_id()
    AND EXISTS (
      SELECT 1 FROM focus_blocks b
      WHERE b.id = block_id AND b.ended_at IS NULL AND are_friends(b.host_id)
    )
  );
CREATE POLICY "Update own presence or host manages" ON focus_participants FOR UPDATE
  USING (user_id = user_id() OR EXISTS (SELECT 1 FROM focus_blocks b WHERE b.id = block_id AND b.host_id = user_id()))
  WITH CHECK (user_id = user_id() OR EXISTS (SELECT 1 FROM focus_blocks b WHERE b.id = block_id AND b.host_id = user_id()));
CREATE POLICY "Leave a block" ON focus_participants FOR DELETE
  USING (user_id = user_id() OR EXISTS (SELECT 1 FROM focus_blocks b WHERE b.id = block_id AND b.host_id = user_id()));
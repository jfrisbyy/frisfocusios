-- Friend graph for multiplayer: directional requests + canonical accepted friendships.
-- Rork Auth mode: RLS keyed to user_id() (the JWT sub), referencing profiles(id).

CREATE TABLE IF NOT EXISTS friend_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  addressee_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','declined')),
  created_at timestamptz NOT NULL DEFAULT now(),
  responded_at timestamptz,
  CONSTRAINT friend_requests_distinct CHECK (requester_id <> addressee_id),
  CONSTRAINT friend_requests_unique UNIQUE (requester_id, addressee_id)
);

ALTER TABLE friend_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Read requests I am part of"
  ON friend_requests FOR SELECT
  USING (user_id() = requester_id OR user_id() = addressee_id);

CREATE POLICY "Send requests as myself"
  ON friend_requests FOR INSERT
  WITH CHECK (user_id() = requester_id);

CREATE POLICY "Respond to or cancel my requests"
  ON friend_requests FOR UPDATE
  USING (user_id() = addressee_id OR user_id() = requester_id)
  WITH CHECK (user_id() = addressee_id OR user_id() = requester_id);

CREATE POLICY "Delete my requests"
  ON friend_requests FOR DELETE
  USING (user_id() = requester_id OR user_id() = addressee_id);

CREATE INDEX IF NOT EXISTS friend_requests_addressee_idx ON friend_requests (addressee_id, status);
CREATE INDEX IF NOT EXISTS friend_requests_requester_idx ON friend_requests (requester_id, status);


CREATE TABLE IF NOT EXISTS friendships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_a text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  user_b text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT friendships_ordered CHECK (user_a < user_b),
  CONSTRAINT friendships_unique UNIQUE (user_a, user_b)
);

ALTER TABLE friendships ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Read my friendships"
  ON friendships FOR SELECT
  USING (user_id() = user_a OR user_id() = user_b);

CREATE POLICY "Create friendship when I accept a request"
  ON friendships FOR INSERT
  WITH CHECK (
    (user_id() = user_a OR user_id() = user_b)
    AND EXISTS (
      SELECT 1 FROM friend_requests r
      WHERE r.status IN ('pending','accepted')
        AND r.addressee_id = user_id()
        AND (
          (r.requester_id = user_a AND r.addressee_id = user_b)
          OR (r.requester_id = user_b AND r.addressee_id = user_a)
        )
    )
  );

CREATE POLICY "Delete my friendships"
  ON friendships FOR DELETE
  USING (user_id() = user_a OR user_id() = user_b);

CREATE INDEX IF NOT EXISTS friendships_user_a_idx ON friendships (user_a);
CREATE INDEX IF NOT EXISTS friendships_user_b_idx ON friendships (user_b);
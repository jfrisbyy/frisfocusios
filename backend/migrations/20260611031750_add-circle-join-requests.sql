CREATE TABLE IF NOT EXISTS circle_join_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES circles(id) ON DELETE CASCADE,
  requester_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now(),
  responded_at timestamptz,
  UNIQUE (circle_id, requester_id)
);

ALTER TABLE circle_join_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Request to join a public approval circle" ON circle_join_requests;
CREATE POLICY "Request to join a public approval circle" ON circle_join_requests
  FOR INSERT WITH CHECK (
    requester_id = user_id()
    AND EXISTS (
      SELECT 1 FROM circles c
      WHERE c.id = circle_join_requests.circle_id
        AND c.visibility = 'public'
        AND c.join_rule = 'approval'
    )
    AND NOT is_circle_member(circle_id)
  );

DROP POLICY IF EXISTS "Read my requests or requests for my circles" ON circle_join_requests;
CREATE POLICY "Read my requests or requests for my circles" ON circle_join_requests
  FOR SELECT USING (
    requester_id = user_id()
    OR my_circle_role(circle_id) = ANY (ARRAY['owner'::text, 'admin'::text])
  );

DROP POLICY IF EXISTS "Owner or admin respond to requests" ON circle_join_requests;
CREATE POLICY "Owner or admin respond to requests" ON circle_join_requests
  FOR UPDATE USING (
    my_circle_role(circle_id) = ANY (ARRAY['owner'::text, 'admin'::text])
  ) WITH CHECK (
    my_circle_role(circle_id) = ANY (ARRAY['owner'::text, 'admin'::text])
  );

DROP POLICY IF EXISTS "Requester cancels own request" ON circle_join_requests;
CREATE POLICY "Requester cancels own request" ON circle_join_requests
  FOR DELETE USING (
    requester_id = user_id()
    OR my_circle_role(circle_id) = ANY (ARRAY['owner'::text, 'admin'::text])
  );

-- Self-join once a request has been approved (the approve flow also
-- lets the owner insert the member row directly; this keeps both paths safe)
DROP POLICY IF EXISTS "Join after an approved request" ON circle_members;
CREATE POLICY "Join after an approved request" ON circle_members
  FOR INSERT WITH CHECK (
    user_id = user_id()
    AND EXISTS (
      SELECT 1 FROM circle_join_requests r
      WHERE r.circle_id = circle_members.circle_id
        AND r.requester_id = user_id()
        AND r.status = 'approved'
    )
  );

-- Directory of public circles the caller is NOT in, with member counts.
-- SECURITY DEFINER so non-members can see counts without reading member rows.
CREATE OR REPLACE FUNCTION discover_public_circles(search text DEFAULT NULL)
RETURNS TABLE (
  id uuid,
  name text,
  type text,
  timeframe_kind text,
  end_date timestamptz,
  collective_unit text,
  collective_target double precision,
  description text,
  join_rule text,
  member_count bigint,
  created_at timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT c.id, c.name, c.type, c.timeframe_kind, c.end_date,
         c.collective_unit, c.collective_target, c.description, c.join_rule,
         (SELECT count(*) FROM circle_members m WHERE m.circle_id = c.id) AS member_count,
         c.created_at
  FROM circles c
  WHERE c.visibility = 'public'
    AND NOT EXISTS (
      SELECT 1 FROM circle_members m2
      WHERE m2.circle_id = c.id AND m2.user_id = user_id()
    )
    AND (c.end_date IS NULL OR c.end_date > now())
    AND (
      search IS NULL OR btrim(search) = ''
      OR c.name ILIKE '%' || btrim(search) || '%'
      OR coalesce(c.description, '') ILIKE '%' || btrim(search) || '%'
    )
  ORDER BY c.created_at DESC
  LIMIT 50;
$$;
-- Esengo entitlements: independent per-product subscription status for the one shared identity.
CREATE TABLE IF NOT EXISTS esengo_entitlements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id text NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  product text NOT NULL CHECK (product IN ('cadence', 'frisfocus')),
  status text NOT NULL DEFAULT 'none' CHECK (status IN ('active', 'trial', 'expired', 'none')),
  renews_at timestamptz,
  source text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (account_id, product)
);

CREATE INDEX IF NOT EXISTS idx_esengo_entitlements_account ON esengo_entitlements (account_id);

ALTER TABLE esengo_entitlements ENABLE ROW LEVEL SECURITY;

-- Read your own entitlements only. No client write policies on purpose: entitlement rows
-- are written server-side by StoreKit validation via the service role (which bypasses RLS).
DROP POLICY IF EXISTS "Read own entitlements" ON esengo_entitlements;
CREATE POLICY "Read own entitlements"
  ON esengo_entitlements FOR SELECT
  USING (user_id() = account_id);

-- Auto-recognition helper: does the CURRENT account hold an active/trial entitlement for a
-- given product? Powers the "they also have product Y" check that offers cross-app linking.
CREATE OR REPLACE FUNCTION esengo_has_product(p_product text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM esengo_entitlements
    WHERE account_id = user_id()
      AND product = p_product
      AND status IN ('active', 'trial')
  );
$$;
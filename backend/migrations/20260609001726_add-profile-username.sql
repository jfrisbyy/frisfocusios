ALTER TABLE profiles ADD COLUMN IF NOT EXISTS username text;

-- Enforce a tidy handle format. Existing rows are NULL, so this is safe to add.
ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_username_format;
ALTER TABLE profiles ADD CONSTRAINT profiles_username_format
  CHECK (username IS NULL OR username ~ '^[a-z0-9_]{3,20}$');

-- One handle per person, case-insensitive.
CREATE UNIQUE INDEX IF NOT EXISTS profiles_username_lower_idx
  ON profiles (lower(username)) WHERE username IS NOT NULL;
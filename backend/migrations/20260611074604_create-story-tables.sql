-- Friendship helper used by story/cheer visibility
CREATE OR REPLACE FUNCTION public.are_friends(other_id text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM friendships f
    WHERE f.user_a = least(user_id(), other_id)
      AND f.user_b = greatest(user_id(), other_id)
  );
$$;

CREATE TABLE IF NOT EXISTS story_posts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  author_id text NOT NULL REFERENCES profiles(id),
  caption text,
  media_path text,
  media_url text,
  media_kind text,
  media_duration double precision,
  circle_id uuid REFERENCES circles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS story_posts_author_idx ON story_posts (author_id, created_at DESC);
CREATE INDEX IF NOT EXISTS story_posts_circle_idx ON story_posts (circle_id, created_at DESC);
ALTER TABLE story_posts ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.can_see_story(p_post_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM story_posts p
    WHERE p.id = p_post_id
      AND (
        p.author_id = user_id()
        OR (p.circle_id IS NOT NULL AND is_circle_member(p.circle_id))
        OR (p.circle_id IS NULL AND are_friends(p.author_id) AND NOT is_blocked(p.author_id))
      )
  );
$$;

CREATE POLICY "Read visible stories" ON story_posts FOR SELECT
  USING (
    author_id = user_id()
    OR (circle_id IS NOT NULL AND is_circle_member(circle_id))
    OR (circle_id IS NULL AND are_friends(author_id) AND NOT is_blocked(author_id))
  );
CREATE POLICY "Post my own stories" ON story_posts FOR INSERT
  WITH CHECK (author_id = user_id() AND (circle_id IS NULL OR is_circle_member(circle_id)));
CREATE POLICY "Delete my own stories" ON story_posts FOR DELETE
  USING (author_id = user_id());

CREATE TABLE IF NOT EXISTS story_likes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id uuid NOT NULL REFERENCES story_posts(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES profiles(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (post_id, user_id)
);
ALTER TABLE story_likes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read likes on visible stories" ON story_likes FOR SELECT
  USING (can_see_story(post_id));
CREATE POLICY "Like visible stories" ON story_likes FOR INSERT
  WITH CHECK (user_id = user_id() AND can_see_story(post_id));
CREATE POLICY "Remove my likes" ON story_likes FOR DELETE
  USING (user_id = user_id());

CREATE TABLE IF NOT EXISTS story_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id uuid NOT NULL REFERENCES story_posts(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES profiles(id),
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS story_comments_post_idx ON story_comments (post_id, created_at);
ALTER TABLE story_comments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Read comments on visible stories" ON story_comments FOR SELECT
  USING (can_see_story(post_id));
CREATE POLICY "Comment on visible stories" ON story_comments FOR INSERT
  WITH CHECK (user_id = user_id() AND can_see_story(post_id));
CREATE POLICY "Delete my comments" ON story_comments FOR DELETE
  USING (user_id = user_id());
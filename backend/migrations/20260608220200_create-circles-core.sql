-- Circles: a shared goal/group owned by one user, with real members keyed to profiles.id.
CREATE TABLE IF NOT EXISTS public.circles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id text NOT NULL REFERENCES public.profiles(id),
  name text NOT NULL,
  type text NOT NULL DEFAULT 'parallel' CHECK (type IN ('parallel','collective')),
  timeframe_kind text NOT NULL DEFAULT 'ongoing' CHECK (timeframe_kind IN ('ongoing','time_boxed')),
  end_date timestamptz,
  collective_unit text,
  collective_target double precision,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.circle_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES public.circles(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES public.profiles(id),
  role text NOT NULL DEFAULT 'member' CHECK (role IN ('owner','admin','member')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (circle_id, user_id)
);

CREATE INDEX IF NOT EXISTS circle_members_user_idx ON public.circle_members(user_id);
CREATE INDEX IF NOT EXISTS circle_members_circle_idx ON public.circle_members(circle_id);

-- SECURITY DEFINER helpers: membership/role/ownership checks that bypass RLS to
-- avoid infinite recursion when a circle_members policy needs to inspect circle_members.
CREATE OR REPLACE FUNCTION public.is_circle_member(p_circle_id uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = public STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.circle_members m
    WHERE m.circle_id = p_circle_id AND m.user_id = public.user_id()
  );
$$;

CREATE OR REPLACE FUNCTION public.my_circle_role(p_circle_id uuid)
RETURNS text LANGUAGE sql SECURITY DEFINER SET search_path = public STABLE AS $$
  SELECT m.role FROM public.circle_members m
  WHERE m.circle_id = p_circle_id AND m.user_id = public.user_id()
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.owns_circle(p_circle_id uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path = public STABLE AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.circles c
    WHERE c.id = p_circle_id AND c.owner_id = public.user_id()
  );
$$;

ALTER TABLE public.circles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.circle_members ENABLE ROW LEVEL SECURITY;

-- circles policies
CREATE POLICY "Members read their circles"
  ON public.circles FOR SELECT
  USING (public.is_circle_member(id) OR owner_id = public.user_id());

CREATE POLICY "Create circles I own"
  ON public.circles FOR INSERT
  WITH CHECK (owner_id = public.user_id());

CREATE POLICY "Owner or admin update circle"
  ON public.circles FOR UPDATE
  USING (public.my_circle_role(id) IN ('owner','admin'))
  WITH CHECK (public.my_circle_role(id) IN ('owner','admin'));

CREATE POLICY "Owner delete circle"
  ON public.circles FOR DELETE
  USING (owner_id = public.user_id());

-- circle_members policies
CREATE POLICY "Members read co-members"
  ON public.circle_members FOR SELECT
  USING (public.is_circle_member(circle_id));

CREATE POLICY "Owner or admin add members"
  ON public.circle_members FOR INSERT
  WITH CHECK (public.owns_circle(circle_id) OR public.my_circle_role(circle_id) IN ('owner','admin'));

CREATE POLICY "Leave or be removed by owner/admin"
  ON public.circle_members FOR DELETE
  USING (user_id = public.user_id() OR public.my_circle_role(circle_id) IN ('owner','admin'));

CREATE POLICY "Owner manages member roles"
  ON public.circle_members FOR UPDATE
  USING (public.my_circle_role(circle_id) = 'owner')
  WITH CHECK (public.my_circle_role(circle_id) = 'owner');

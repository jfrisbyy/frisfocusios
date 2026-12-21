-- Shared task list for a parallel circle.
CREATE TABLE IF NOT EXISTS public.circle_tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES public.circles(id) ON DELETE CASCADE,
  title text NOT NULL,
  point_value int,
  position int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS circle_tasks_circle_idx ON public.circle_tasks(circle_id);

-- Per-member completion of a circle task on a given local day.
CREATE TABLE IF NOT EXISTS public.circle_task_completions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES public.circles(id) ON DELETE CASCADE,
  task_id uuid NOT NULL REFERENCES public.circle_tasks(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES public.profiles(id),
  completed_on date NOT NULL DEFAULT current_date,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (task_id, user_id, completed_on)
);
CREATE INDEX IF NOT EXISTS circle_task_completions_circle_idx ON public.circle_task_completions(circle_id);

-- A member's contribution toward a collective circle's shared target.
CREATE TABLE IF NOT EXISTS public.circle_contributions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  circle_id uuid NOT NULL REFERENCES public.circles(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES public.profiles(id),
  amount double precision NOT NULL,
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS circle_contributions_circle_idx ON public.circle_contributions(circle_id);

ALTER TABLE public.circle_tasks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.circle_task_completions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.circle_contributions ENABLE ROW LEVEL SECURITY;

-- circle_tasks: any member reads; owner/admin manage.
CREATE POLICY "Members read tasks"
  ON public.circle_tasks FOR SELECT
  USING (public.is_circle_member(circle_id));
CREATE POLICY "Owner/admin insert tasks"
  ON public.circle_tasks FOR INSERT
  WITH CHECK (public.my_circle_role(circle_id) IN ('owner','admin'));
CREATE POLICY "Owner/admin update tasks"
  ON public.circle_tasks FOR UPDATE
  USING (public.my_circle_role(circle_id) IN ('owner','admin'))
  WITH CHECK (public.my_circle_role(circle_id) IN ('owner','admin'));
CREATE POLICY "Owner/admin delete tasks"
  ON public.circle_tasks FOR DELETE
  USING (public.my_circle_role(circle_id) IN ('owner','admin'));

-- completions: members read each other's; you log/remove only your own.
CREATE POLICY "Members read completions"
  ON public.circle_task_completions FOR SELECT
  USING (public.is_circle_member(circle_id));
CREATE POLICY "Log own completions"
  ON public.circle_task_completions FOR INSERT
  WITH CHECK (user_id = public.user_id() AND public.is_circle_member(circle_id));
CREATE POLICY "Remove own completions"
  ON public.circle_task_completions FOR DELETE
  USING (user_id = public.user_id());

-- contributions: members read each other's; you add/remove only your own.
CREATE POLICY "Members read contributions"
  ON public.circle_contributions FOR SELECT
  USING (public.is_circle_member(circle_id));
CREATE POLICY "Add own contributions"
  ON public.circle_contributions FOR INSERT
  WITH CHECK (user_id = public.user_id() AND public.is_circle_member(circle_id));
CREATE POLICY "Remove own contributions"
  ON public.circle_contributions FOR DELETE
  USING (user_id = public.user_id());

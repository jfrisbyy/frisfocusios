-- Blocking inside a shared circle (REQ-191, VISION §15 Decision).
--
-- Two people who block each other both stay in the circle, but each stops
-- seeing the other's activity there. Clips (story_posts) and Golden Hour
-- captures were already block-aware; the per-member progress rows
-- (check-offs and contributions) now are too. Membership itself is untouched.

create policy "Hide check-offs across a block"
  on public.circle_task_completions as restrictive for select
  using (user_id = public.user_id() or not public.is_blocked(user_id));

create policy "Hide contributions across a block"
  on public.circle_contributions as restrictive for select
  using (user_id = public.user_id() or not public.is_blocked(user_id));

drop policy if exists "Leave or be removed by owner/admin" on public.circle_members;

create policy "Leave, or be removed by owner or admin"
  on public.circle_members
  for delete
  using (
    user_id = public.user_id()
    or (
      public.my_circle_role(circle_id) = 'owner'
      and role <> 'owner'
    )
    or (
      public.my_circle_role(circle_id) = 'admin'
      and role = 'member'
    )
  );
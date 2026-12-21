create or replace function public.transfer_circle_ownership(
  p_circle_id uuid,
  p_to_user text
)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_me text := public.user_id();
begin
  if v_me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.circles c
    where c.id = p_circle_id and c.owner_id = v_me
  ) then
    raise exception 'Only the circle owner can transfer ownership'
      using errcode = '42501';
  end if;

  if p_to_user = v_me then
    raise exception 'That circle is already yours' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.circle_members m
    where m.circle_id = p_circle_id and m.user_id = p_to_user
  ) then
    raise exception 'Ownership can only pass to another member'
      using errcode = '22023';
  end if;

  update public.circle_members
     set role = 'owner'
   where circle_id = p_circle_id and user_id = p_to_user;

  update public.circle_members
     set role = 'member'
   where circle_id = p_circle_id and user_id = v_me;

  update public.circles
     set owner_id = p_to_user
   where id = p_circle_id;
end;
$function$;

revoke execute on function public.transfer_circle_ownership(uuid, text) from anon;
revoke execute on function public.transfer_circle_ownership(uuid, text) from public;
grant execute on function public.transfer_circle_ownership(uuid, text) to authenticated;
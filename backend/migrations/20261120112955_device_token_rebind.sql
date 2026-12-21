-- Let a device token follow whoever is signed in on the device.
-- (Full rationale lives in backend/migrations/20261120000001_device_token_rebind.sql.)
create or replace function public.claim_device_token(p_token text)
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

  if p_token is null or p_token !~ '^[0-9a-f]{32,512}$' then
    raise exception 'Not a device token' using errcode = '22023';
  end if;

  delete from public.device_tokens
   where token = p_token and user_id <> v_me;

  insert into public.device_tokens (token, user_id, platform, updated_at)
  values (p_token, v_me, 'ios', now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        updated_at = now();
end;
$function$;

revoke execute on function public.claim_device_token(text) from public;
revoke execute on function public.claim_device_token(text) from anon;
grant execute on function public.claim_device_token(text) to authenticated;
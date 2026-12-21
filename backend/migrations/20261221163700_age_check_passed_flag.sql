-- The age check's outcome follows the account (VISION §2.3, REQ-022): an
-- account that passed on one phone skips the check on the next. Only the
-- outcome is stored, never a birth date.
--
-- profiles is column-granted to signed-in readers (lock_down_profiles), so
-- a new column is readable by no one until granted; it is deliberately
-- never granted. The owner reads and writes their own flag through the two
-- functions below, which act on the caller's row only. Direct writes stay
-- under the existing own-row update policy.
alter table public.profiles
  add column if not exists age_check_passed boolean not null default false;

create or replace function public.my_age_check_passed()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.age_check_passed from public.profiles p where p.id = public.user_id()),
    false)
$$;

create or replace function public.record_age_check_passed()
returns void
language sql
security definer
set search_path = public
as $$
  update public.profiles
     set age_check_passed = true
   where id = public.user_id()
     and public.user_id() is not null
$$;

revoke all on function public.my_age_check_passed() from public, anon;
revoke all on function public.record_age_check_passed() from public, anon;
grant execute on function public.my_age_check_passed() to authenticated, service_role;
grant execute on function public.record_age_check_passed() to authenticated, service_role;

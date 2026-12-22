-- A pact's lifecycle is a fixed path (REQ-210, VISION §18).
--
-- The policies already limit every change to the pact's two people. This
-- adds the shape of the path itself, so no client can write a pact into a
-- state the product doesn't have:
--   • status is one of pending / active / completed / declined;
--   • the two people never change;
--   • only the invited partner accepts or declines (a proposer can't
--     accept their own pact); accepting opens the window for both;
--   • an active pact ends as completed (by hand or when the window runs
--     out), and a completed or declined pact never comes back;
--   • leaving deletes the row, and its tasks and progress with it
--     (ON DELETE CASCADE), for both people. No record is kept.

alter table public.pacts
  add constraint pacts_status_known
  check (status in ('pending', 'active', 'completed', 'declined')) not valid;
alter table public.pacts validate constraint pacts_status_known;

create or replace function public.pact_lifecycle_guard()
returns trigger
language plpgsql
set search_path to 'public'
as $$
declare
  me text := public.user_id();
begin
  if new.proposer_id is distinct from old.proposer_id or new.partner_id is distinct from old.partner_id then
    raise exception 'a pact''s two people never change' using errcode = '42501';
  end if;
  if new.status = old.status then
    return new;
  end if;
  if old.status = 'pending' and new.status in ('active', 'declined') then
    -- Service-role writes (no caller) are trusted; a person must be the partner.
    if me is not null and me <> old.partner_id then
      raise exception 'only the invited partner answers a pact' using errcode = '42501';
    end if;
    if new.status = 'active' then
      new.start_date := coalesce(new.start_date, current_date);
      new.end_date := coalesce(new.end_date, new.start_date + new.duration_days);
    end if;
    new.responded_at := coalesce(new.responded_at, now());
    return new;
  end if;
  if old.status = 'active' and new.status = 'completed' then
    return new;
  end if;
  raise exception 'a pact can''t go from % to %', old.status, new.status using errcode = '42501';
end;
$$;

drop trigger if exists pact_lifecycle_guard on public.pacts;
create trigger pact_lifecycle_guard
  before update on public.pacts
  for each row execute function public.pact_lifecycle_guard();

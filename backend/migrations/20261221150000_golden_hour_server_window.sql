-- Golden Hour posting rules are enforced by the database (VISION.md §17
-- "Posting rules", REQ-201).
--
-- Before this, golden_hour_posts accepted any row a circle member sent:
-- fired_at, posted_at and seconds_to_spare were all client-supplied. A
-- client could post hours after the moment, or backdate / forward-date
-- fired_at so the wall (and the golden-hour-sweep, which keys off fired_at)
-- saw whatever it claimed. Size was only checked on the phone.
--
-- Now a BEFORE INSERT trigger:
--   * computes the fire instant itself from the circle's settings: fixed
--     mode uses fire_minute, turns mode uses today's golden_hour_picks row
--     (surprise time when nobody picked), surprise mode uses the same
--     FNV-1a minute every device computes (GoldenHourSchedule.surpriseMinute).
--     The instant is midnight of `day` in the circle's time_zone plus the
--     minute, exactly as GoldenHourSchedule.fireDate does it;
--   * refuses the post unless now() is inside [fire, fire + 5 minutes];
--   * refuses a client-supplied fired_at that is not that instant (a
--     minute of slack for rounding), then stores the server's value, and
--     sets posted_at and seconds_to_spare from now();
--   * refuses media that is not the poster's own object in this circle's
--     day folder of the golden-hour bucket, or whose stored size is over
--     the bucket's file_size_limit (200 MB).
-- Refusals raise SQLSTATE 42501 (insufficient_privilege), like RLS.

create or replace function public.golden_hour_surprise_minute(p_circle_id uuid, p_day date)
returns integer
language plpgsql
immutable
set search_path to 'public'
as $function$
declare
  bytes bytea := convert_to(lower(p_circle_id::text) || '#' || to_char(p_day, 'YYYY-MM-DD'), 'UTF8');
  h numeric := 14695981039346656037;          -- 0xcbf29ce484222325
  m numeric := 18446744073709551616;          -- 2^64
  lo integer;
  i integer;
begin
  for i in 0 .. length(bytes) - 1 loop
    lo := (h % 256)::integer;
    h := h - lo + (lo # get_byte(bytes, i));  -- xor the low byte
    h := (h * 1099511628211) % m;             -- * 0x100000001b3, wrapping
  end loop;
  return 540 + (h % 540)::integer;            -- 9:00 ..< 18:00
end;
$function$;

create or replace function public.golden_hour_fire_at(p_circle_id uuid, p_day date)
returns timestamptz
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  s public.golden_hour_settings;
  minute integer;
begin
  select * into s from public.golden_hour_settings where circle_id = p_circle_id;
  if not found or not s.enabled then
    return null;
  end if;
  if s.mode = 'fixed' then
    minute := s.fire_minute;
  elsif s.mode = 'turns' then
    select p.fire_minute into minute from public.golden_hour_picks p
      where p.circle_id = p_circle_id and p.day = p_day;
    minute := coalesce(minute, public.golden_hour_surprise_minute(p_circle_id, p_day));
  else
    minute := public.golden_hour_surprise_minute(p_circle_id, p_day);
  end if;
  return (p_day::timestamp at time zone s.time_zone) + make_interval(mins => minute);
end;
$function$;

create or replace function public.golden_hour_post_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  fire timestamptz;
  obj_size bigint;
  size_limit bigint;
begin
  begin
    fire := public.golden_hour_fire_at(new.circle_id, new.day);
  exception when invalid_parameter_value then
    fire := null;  -- unknown time_zone
  end;
  if fire is null then
    raise exception 'Golden Hour is not on for this circle' using errcode = 'insufficient_privilege';
  end if;
  if now() < fire or now() > fire + interval '5 minutes' then
    raise exception 'The 5-minute Golden Hour window is closed' using errcode = 'insufficient_privilege';
  end if;
  if new.fired_at is not null and abs(extract(epoch from new.fired_at - fire)) > 60 then
    raise exception 'fired_at does not match this circle''s Golden Hour' using errcode = 'insufficient_privilege';
  end if;

  if new.media_path is not null then
    if (storage.foldername(new.media_path))[1] is distinct from new.circle_id::text
       or (storage.foldername(new.media_path))[2] is distinct from to_char(new.day, 'YYYY-MM-DD')
       or not starts_with(storage.filename(new.media_path), new.user_id || '-') then
      raise exception 'Golden Hour media must be your own upload for this circle and day'
        using errcode = 'insufficient_privilege';
    end if;
    select (o.metadata->>'size')::bigint into obj_size
      from storage.objects o
      where o.bucket_id = 'golden-hour' and o.name = new.media_path;
    select coalesce(b.file_size_limit, 209715200) into size_limit
      from storage.buckets b where b.id = 'golden-hour';
    if obj_size is null then
      raise exception 'Golden Hour media is missing' using errcode = 'insufficient_privilege';
    end if;
    if obj_size > coalesce(size_limit, 209715200) then
      raise exception 'Golden Hour media is too large' using errcode = 'insufficient_privilege';
    end if;
  end if;

  new.fired_at := fire;
  new.posted_at := now();
  new.seconds_to_spare := greatest(0, floor(extract(epoch from fire + interval '5 minutes' - now())))::integer;
  return new;
end;
$function$;

revoke execute on function public.golden_hour_fire_at(uuid, date) from public, anon, authenticated;
revoke execute on function public.golden_hour_post_guard() from public, anon, authenticated;

drop trigger if exists golden_hour_post_guard on public.golden_hour_posts;
create trigger golden_hour_post_guard
  before insert on public.golden_hour_posts
  for each row execute function public.golden_hour_post_guard();

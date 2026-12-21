-- Friend-gated season cards + server-side share tiers.
-- Moves the season card off the anyone-readable profiles row into an
-- owner-only table, read by friends exclusively through a definer RPC
-- that enforces friendship, blocks, and quiet-tier trimming.

create table if not exists public.season_cards (
  user_id text primary key references public.profiles(id) on delete cascade,
  card text,
  updated_at timestamptz not null default now()
);
alter table public.season_cards enable row level security;

drop policy if exists "Own season card" on public.season_cards;
create policy "Own season card" on public.season_cards
  for all using (user_id() = user_id) with check (user_id() = user_id);

create table if not exists public.share_tiers (
  owner_id text not null references public.profiles(id) on delete cascade,
  friend_id text not null references public.profiles(id) on delete cascade,
  tier text not null check (tier in ('full','quiet')),
  updated_at timestamptz not null default now(),
  primary key (owner_id, friend_id)
);
alter table public.share_tiers enable row level security;

drop policy if exists "Owner manages own tiers" on public.share_tiers;
create policy "Owner manages own tiers" on public.share_tiers
  for all using (user_id() = owner_id) with check (user_id() = owner_id);

drop policy if exists "Friend reads own edge" on public.share_tiers;
create policy "Friend reads own edge" on public.share_tiers
  for select using (user_id() = friend_id);

-- Safe JSON cast: app-written cards should always parse, but a bad
-- payload must degrade to "no card", never break the whole RPC.
create or replace function public.try_jsonb(t text) returns jsonb
language plpgsql immutable as $$
begin
  return t::jsonb;
exception when others then
  return null;
end $$;

create or replace function public.get_season_cards(target_ids text[])
returns table(user_id text, card text, tier text)
language sql
security definer
set search_path = public
as $$
  select
    sc.user_id,
    case
      when sc.user_id = user_id() then sc.card
      when coalesce(st.tier, 'full') = 'quiet' then
        case when public.try_jsonb(sc.card) is null then null
             else (public.try_jsonb(sc.card)
                     - 'milestones' - 'intention' - 'pastSeasons'
                     - 'milestonesDone' - 'milestonesTotal')::text
        end
      else sc.card
    end as card,
    case when sc.user_id = user_id() then 'full' else coalesce(st.tier, 'full') end as tier
  from public.season_cards sc
  left join public.share_tiers st
    on st.owner_id = sc.user_id and st.friend_id = user_id()
  where sc.user_id = any(target_ids)
    and (
      sc.user_id = user_id()
      or (
        exists (
          select 1 from public.friendships f
          where (f.user_a = user_id() and f.user_b = sc.user_id)
             or (f.user_b = user_id() and f.user_a = sc.user_id)
        )
        and not exists (
          select 1 from public.blocks b
          where (b.blocker_id = user_id() and b.blocked_id = sc.user_id)
             or (b.blocker_id = sc.user_id and b.blocked_id = user_id())
        )
      )
    )
$$;

revoke execute on function public.get_season_cards(text[]) from anon;
grant execute on function public.get_season_cards(text[]) to authenticated;

-- Backfill from the previously-public column, newest data wins…
insert into public.season_cards (user_id, card)
select id, season_card from public.profiles where season_card is not null
on conflict (user_id) do update set card = excluded.card, updated_at = now();

-- …then clear the anyone-readable surface for good.
update public.profiles set season_card = null where season_card is not null;
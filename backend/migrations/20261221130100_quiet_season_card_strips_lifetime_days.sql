-- Quiet-tier season cards strip every count (REQ-172, VISION.md §14: Quiet
-- is "season + mood line only"; "quiet strips milestones, intention, past
-- seasons and counts"). get_season_cards already removed milestonesDone
-- and milestonesTotal but still returned lifetimeDays, a count, to Quiet
-- friends. Friendship and block gating are unchanged. The app decodes
-- lifetimeDays as optional, so a missing key reads as "no count".

create or replace function public.get_season_cards(target_ids text[])
returns table(user_id text, card text, tier text)
language sql
security definer
set search_path to 'public'
as $function$
  select
    sc.user_id,
    case
      when sc.user_id = user_id() then sc.card
      when coalesce(st.tier, 'open') = 'quiet' then
        case when public.try_jsonb(sc.card) is null then null
             else (public.try_jsonb(sc.card)
                     - 'milestones' - 'intention' - 'pastSeasons'
                     - 'milestonesDone' - 'milestonesTotal' - 'lifetimeDays')::text
        end
      else sc.card
    end as card,
    case
      when sc.user_id = user_id() then 'full'
      else coalesce(st.tier, 'open')
    end as tier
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
$function$;

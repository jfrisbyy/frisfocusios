-- Any circle member may insert an event row for their circle. This is
-- required for recurring-series occurrences: each member's device
-- derives the same deterministic occurrence id, and whichever device
-- spawns first must be able to write it even when the series was
-- created by someone else. creator_id stays the series creator.
drop policy if exists "Members create events" on public.circle_events;
create policy "Members create events" on public.circle_events
  for insert with check (is_circle_member(circle_id));
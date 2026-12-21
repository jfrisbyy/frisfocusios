-- Cadence outcome events: server-side idempotency.
-- The iOS app retries queued inserts after network failures; without a unique
-- key a flush whose insert succeeded but whose response was lost re-inserts
-- duplicates. client_event_id is a client-generated dedup key; the unique index
-- (NULLs distinct, so legacy rows are unaffected) lets the app upsert with
-- ON CONFLICT DO NOTHING.
alter table public.cadence_outcome_events
  add column if not exists client_event_id text;

create unique index if not exists cadence_outcome_events_account_event_unique
  on public.cadence_outcome_events (account_id, client_event_id);
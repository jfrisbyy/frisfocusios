-- Supabase's default privileges hand ALL on a new public table to anon
-- and authenticated, so the previous migration's insert-only *policy*
-- sat on top of a table-level SELECT grant. RLS would still have
-- returned nothing (there is no select policy), but "no policy" is a
-- weaker guarantee than "no grant" — the same trap this schema has now
-- hit three times, with column privileges on profiles and with PUBLIC
-- EXECUTE on the RPCs.
--
-- Take everything back and hand out only the one verb this table exists
-- for. After this, a client cannot read diagnostics even if a policy is
-- added by mistake later.

revoke all on public.diagnostics_events from anon, authenticated, public;
grant insert on public.diagnostics_events to authenticated;
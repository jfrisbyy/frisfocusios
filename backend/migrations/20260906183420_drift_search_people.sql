-- DRIFT (repo only, not in the live migration ledger).
-- public.search_people existed on the live project before
-- 20260906183421_revoke_anon_rpc_execute, but no migration created it: it was
-- made outside the migration history. Its original body is lost, so this
-- recreates it with the live body read on 2026-12-21. That body calls
-- is_suspended(), which only arrives in 20261120113053_account_suspension
-- (which also replaces this function), so body checks are off here.
set check_function_bodies = off;
CREATE OR REPLACE FUNCTION public.search_people(q text)
 RETURNS TABLE(id text, name text, username text, avatar_url text, header_url text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  SELECT p.id, p.name, p.username, p.avatar_url, p.header_url
  FROM profiles p
  WHERE user_id() IS NOT NULL
    AND length(btrim(q)) >= 2
    AND p.id <> user_id()
    AND COALESCE(p.is_test, false) = false
    AND NOT is_blocked(p.id)
    AND NOT is_suspended(p.id)
    AND (
      p.name ILIKE '%' || btrim(q) || '%'
      OR p.username ILIKE '%' || ltrim(btrim(q), '@') || '%'
      OR (position('@' in btrim(q)) > 1 AND lower(p.email) = lower(btrim(q)))
    )
  ORDER BY (lower(COALESCE(p.username, '')) = lower(ltrim(btrim(q), '@'))) DESC,
           p.name NULLS LAST
  LIMIT 20;
$function$;
reset check_function_bodies;

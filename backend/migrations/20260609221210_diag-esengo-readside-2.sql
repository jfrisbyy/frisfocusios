DO $$
DECLARE
  r_count int; e_count int; unconsumed int; ent_count int; prof_count int; rec record;
BEGIN
  SELECT count(*) INTO r_count FROM public.cadence_routines;
  SELECT count(*) INTO e_count FROM public.cadence_outcome_events;
  SELECT count(*) INTO unconsumed FROM public.cadence_outcome_events WHERE consumed_by_frisfocus = false;
  SELECT count(*) INTO ent_count FROM public.esengo_entitlements;
  SELECT count(*) INTO prof_count FROM public.profiles;
  RAISE WARNING 'ESENGODIAG db=% routines=% events=% unconsumed=% entitlements=% profiles=%', current_database(), r_count, e_count, unconsumed, ent_count, prof_count;
  FOR rec IN SELECT id, COALESCE(name,'(no name)') AS nm, COALESCE(email,'(no email)') AS em FROM public.profiles ORDER BY created_at NULLS LAST LOOP
    RAISE WARNING 'ESENGODIAG profile id=% name=% email=%', rec.id, rec.nm, rec.em;
  END LOOP;
  FOR rec IN SELECT account_id, count(*) AS c FROM public.cadence_routines GROUP BY account_id LOOP
    RAISE WARNING 'ESENGODIAG routine_owner account_id=% rows=%', rec.account_id, rec.c;
  END LOOP;
  FOR rec IN SELECT account_id, count(*) AS c FROM public.cadence_outcome_events GROUP BY account_id LOOP
    RAISE WARNING 'ESENGODIAG event_owner account_id=% rows=%', rec.account_id, rec.c;
  END LOOP;
END $$;
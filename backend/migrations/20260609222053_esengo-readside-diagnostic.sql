DO $$
DECLARE
  r_count int; e_count int; ent_count int; p_count int; rec record;
BEGIN
  SELECT count(*) INTO r_count FROM public.cadence_routines;
  SELECT count(*) INTO e_count FROM public.cadence_outcome_events;
  SELECT count(*) INTO ent_count FROM public.esengo_entitlements;
  SELECT count(*) INTO p_count FROM public.profiles;
  RAISE WARNING 'ESENGO_DIAG counts routines=% events=% entitlements=% profiles=%', r_count, e_count, ent_count, p_count;
  FOR rec IN SELECT id, email FROM public.profiles LOOP
    RAISE WARNING 'ESENGO_DIAG profile id=% email=%', rec.id, rec.email;
  END LOOP;
  FOR rec IN SELECT account_id, count(*) AS n FROM public.cadence_routines GROUP BY account_id LOOP
    RAISE WARNING 'ESENGO_DIAG routine_account account_id=% n=%', rec.account_id, rec.n;
  END LOOP;
  FOR rec IN SELECT account_id, event_type, verified, consumed_by_frisfocus, count(*) AS n FROM public.cadence_outcome_events GROUP BY account_id, event_type, verified, consumed_by_frisfocus LOOP
    RAISE WARNING 'ESENGO_DIAG event_account account_id=% type=% verified=% consumed=% n=%', rec.account_id, rec.event_type, rec.verified, rec.consumed_by_frisfocus, rec.n;
  END LOOP;
  FOR rec IN SELECT account_id, product, status FROM public.esengo_entitlements LOOP
    RAISE WARNING 'ESENGO_DIAG entitlement account_id=% product=% status=%', rec.account_id, rec.product, rec.status;
  END LOOP;
END $$;
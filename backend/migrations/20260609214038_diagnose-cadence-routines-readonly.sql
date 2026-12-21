DO $$
DECLARE
  r RECORD;
  routine_count INT;
  event_count INT;
  ent_count INT;
  profile_count INT;
BEGIN
  SELECT count(*) INTO routine_count FROM public.cadence_routines;
  SELECT count(*) INTO event_count FROM public.cadence_outcome_events;
  SELECT count(*) INTO ent_count FROM public.esengo_entitlements;
  SELECT count(*) INTO profile_count FROM public.profiles;
  RAISE WARNING 'CADENCE_DIAG counts routines=% events=% entitlements=% profiles=%', routine_count, event_count, ent_count, profile_count;

  FOR r IN SELECT account_id, id, name, kind, step_count, est_minutes, created_at FROM public.cadence_routines ORDER BY created_at LOOP
    RAISE WARNING 'CADENCE_DIAG routine account=% id=% name=% kind=% steps=% min=% created=%', r.account_id, r.id, r.name, r.kind, r.step_count, r.est_minutes, r.created_at;
  END LOOP;

  FOR r IN SELECT account_id, product, status, renews_at FROM public.esengo_entitlements ORDER BY account_id LOOP
    RAISE WARNING 'CADENCE_DIAG entitlement account=% product=% status=% renews=%', r.account_id, r.product, r.status, r.renews_at;
  END LOOP;

  FOR r IN SELECT account_id, event_type, routine_id, verified, consumed_by_frisfocus, occurred_at FROM public.cadence_outcome_events ORDER BY occurred_at DESC LIMIT 20 LOOP
    RAISE WARNING 'CADENCE_DIAG event account=% type=% routine=% verified=% consumed=% at=%', r.account_id, r.event_type, r.routine_id, r.verified, r.consumed_by_frisfocus, r.occurred_at;
  END LOOP;
END $$;
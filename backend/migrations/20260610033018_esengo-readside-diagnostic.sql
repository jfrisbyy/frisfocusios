DO $$
DECLARE
  r RECORD;
  cnt INT;
BEGIN
  SELECT count(*) INTO cnt FROM profiles;
  RAISE WARNING 'ESENGO_DIAG profiles_total=%', cnt;
  FOR r IN SELECT id, email, name, created_at FROM profiles ORDER BY created_at LOOP
    RAISE WARNING 'ESENGO_DIAG profile id=[%] email=[%] name=[%] created=[%]', r.id, r.email, r.name, r.created_at;
  END LOOP;

  SELECT count(*) INTO cnt FROM cadence_routines;
  RAISE WARNING 'ESENGO_DIAG routines_total=%', cnt;
  FOR r IN SELECT id, account_id, name, kind, step_count, est_minutes, created_at FROM cadence_routines ORDER BY created_at LOOP
    RAISE WARNING 'ESENGO_DIAG routine id=[%] account_id=[%] name=[%] kind=[%] steps=[%] mins=[%]', r.id, r.account_id, r.name, r.kind, r.step_count, r.est_minutes;
  END LOOP;

  SELECT count(*) INTO cnt FROM cadence_outcome_events;
  RAISE WARNING 'ESENGO_DIAG events_total=%', cnt;
  FOR r IN SELECT id, account_id, event_type, routine_id, verified, consumed_by_frisfocus FROM cadence_outcome_events ORDER BY created_at LOOP
    RAISE WARNING 'ESENGO_DIAG event id=[%] account_id=[%] type=[%] routine_id=[%] verified=[%] consumed=[%]', r.id, r.account_id, r.event_type, r.routine_id, r.verified, r.consumed_by_frisfocus;
  END LOOP;

  SELECT count(*) INTO cnt FROM esengo_entitlements;
  RAISE WARNING 'ESENGO_DIAG entitlements_total=%', cnt;
  FOR r IN SELECT account_id, product, status FROM esengo_entitlements LOOP
    RAISE WARNING 'ESENGO_DIAG entitlement account_id=[%] product=[%] status=[%]', r.account_id, r.product, r.status;
  END LOOP;

  FOR r IN SELECT pg_get_functiondef(p.oid) AS def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE p.proname = 'user_id' AND n.nspname = 'public' LOOP
    RAISE WARNING 'ESENGO_DIAG user_id_fn=[%]', r.def;
  END LOOP;
END $$;
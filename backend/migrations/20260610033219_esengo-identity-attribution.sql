DO $$
DECLARE
  r RECORD;
BEGIN
  FOR r IN SELECT user_id, platform, created_at, updated_at FROM device_tokens ORDER BY updated_at DESC LOOP
    RAISE WARNING 'ESENGO_ATTR device_token id=[%] platform=[%] updated=[%]', r.user_id, r.platform, r.updated_at;
  END LOOP;
  FOR r IN SELECT owner_id AS id, count(*) c FROM circles GROUP BY owner_id LOOP
    RAISE WARNING 'ESENGO_ATTR circles_owned id=[%] count=[%]', r.id, r.c;
  END LOOP;
  FOR r IN SELECT user_id AS id, count(*) c FROM circle_members GROUP BY user_id LOOP
    RAISE WARNING 'ESENGO_ATTR circle_member id=[%] count=[%]', r.id, r.c;
  END LOOP;
  FOR r IN SELECT id, count(*) c FROM (SELECT user_a AS id FROM friendships UNION ALL SELECT user_b FROM friendships) t GROUP BY id LOOP
    RAISE WARNING 'ESENGO_ATTR friendship_party id=[%] count=[%]', r.id, r.c;
  END LOOP;
  FOR r IN SELECT id, count(*) c FROM (SELECT requester_id AS id FROM friend_requests UNION ALL SELECT addressee_id FROM friend_requests) t GROUP BY id LOOP
    RAISE WARNING 'ESENGO_ATTR friend_request_party id=[%] count=[%]', r.id, r.c;
  END LOOP;
  FOR r IN SELECT id, count(*) c FROM (SELECT sender_id AS id FROM direct_messages UNION ALL SELECT recipient_id FROM direct_messages) t GROUP BY id LOOP
    RAISE WARNING 'ESENGO_ATTR dm_party id=[%] count=[%]', r.id, r.c;
  END LOOP;
END $$;
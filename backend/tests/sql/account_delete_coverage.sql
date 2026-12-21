-- Account deletion reaches every column that holds a user id (G-034, REQ-012).
--
-- On the fully migrated schema, every public column that can hold an
-- account id must be one of:
--   * a foreign key to profiles(id) with ON DELETE CASCADE or SET NULL, so
--     it goes (or is anonymised) with the profile row; or
--   * in `handled` below: a column backend/functions/delete-account/index.ts
--     deletes or nulls explicitly before it deletes the profile; or
--   * in `kept` below, with the reason it deliberately survives.
--
-- A column that holds a user id is: any column with a foreign key to
-- profiles(id), plus any text column named *_id, *_by, user_a or user_b
-- (profile ids are Rork `sub` strings, so uuid/bigint *_id columns never
-- hold one). `not_account` lists the few text *_id columns that do not.
--
-- KEEP `handled` IN SYNC WITH backend/functions/delete-account/index.ts:
-- adding a user-id column without a cascade and without a delete-account
-- step fails here, and so does a stale entry for a column that is gone.
-- The same exclusions live in backend/functions/delete-account/fakes_test.ts
-- (NOT_ACCOUNT_IDS) and index_test.ts (KEPT).

do $$
declare
  -- Deleted or nulled by delete-account (index.ts), step name in comments.
  handled text[] := array[
    'blocks.blocked_id', 'blocks.blocker_id',                         -- blocks
    'cheers.recipient_id', 'cheers.sender_id',                        -- cheers
    'circles.owner_id',                                               -- owned circles
    'circle_members.user_id',                                         -- my membership rows
    'circle_invitations.inviter_id', 'circle_invitations.invitee_id', -- my membership rows
    'circle_contributions.user_id',                                   -- my circle activity
    'circle_task_completions.user_id',                                -- my circle activity
    'circle_event_checkins.user_id', 'circle_event_rsvps.user_id',    -- my circle activity
    'circle_events.creator_id',                                       -- my created events
    'golden_hour_posts.user_id', 'golden_hour_picks.picker_id',       -- my golden hour
    'golden_hour_settings.updated_by',                                -- my golden hour (nulled)
    'pacts.proposer_id', 'pacts.partner_id',                          -- pacts
    'pact_completions.user_id',                                       -- pacts
    'focus_blocks.host_id', 'focus_participants.user_id',             -- focus
    'story_posts.author_id', 'story_comments.user_id',                -- stories
    'story_likes.user_id',                                            -- stories
    'mutes.muter_id', 'mutes.muted_id',                               -- mutes
    'reports.reporter_id',                                            -- reports (deleted)
    'reports.reported_user_id', 'reports.reviewer_id',                -- reports (nulled)
    'moderation_actions.subject_user_id',                             -- reports (nulled)
    'moderation_actions.target_id',                                   -- reports (nulled)
    'notes.user_id', 'note_folders.user_id',                          -- journal
    'season_sync.user_id',                                            -- season history
    'contact_keys.user_id'                                            -- contact keys
  ];
  -- Deliberately survive account deletion.
  kept text[] := array[
    'moderation_actions.moderator_id'  -- staff audit trail (NOT NULL); the actor is a moderator
  ];
  -- Text *_id columns that never hold an account id.
  not_account text[] := array[
    'cadence_outcome_events.client_event_id'  -- client-generated dedup key for one event
  ];
  r record;
  missing text[] := '{}';
  stale text[] := '{}';
  covered text[] := '{}';
  n int := 0;
  name text;
begin
  assert to_regclass('public.profiles') is not null, 'profiles table missing';

  for r in
    with fk as (
      select con.conrelid, con.conkey[1] as attnum, con.confdeltype
      from pg_constraint con
      where con.contype = 'f'
        and con.confrelid = 'public.profiles'::regclass
        and array_length(con.conkey, 1) = 1
    )
    select c.relname as tbl, a.attname as col,
           format_type(a.atttypid, a.atttypmod) as typ,
           (select string_agg(fk.confdeltype::text, '') from fk
             where fk.conrelid = c.oid and fk.attnum = a.attnum) as deltypes
    from pg_class c
    join pg_namespace ns on ns.oid = c.relnamespace and ns.nspname = 'public'
    join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
    where c.relkind in ('r', 'p')
      and not (c.relname = 'profiles' and a.attname = 'id')
    order by 1, 2
  loop
    name := r.tbl || '.' || r.col;
    continue when r.deltypes is null
      and not (r.typ = 'text' and r.col ~ '(_id|_by)$|^user_[ab]$');
    continue when r.deltypes is null and name = any(not_account);
    n := n + 1;
    if r.deltypes ~ '[cn]' then
      covered := covered || name;
    elsif not (name = any(handled) or name = any(kept)) then
      missing := missing || format('%s (%s)',
        name, coalesce('fk on delete ' || r.deltypes, 'no fk to profiles'));
    end if;
  end loop;

  assert cardinality(missing) = 0, format(
    'user-id columns that neither cascade / set null from profiles nor are handled by delete-account: %s',
    array_to_string(missing, ', '));

  -- Sanity: the scan found the schema, including tables the vision names.
  assert n > 40, format('only %s user-id columns found; is the schema migrated?', n);
  assert 'mutes.muter_id' = any(handled || covered), 'mutes not seen';
  assert 'proof_library.user_id' = any(covered), 'proof_library.user_id should cascade';
  assert 'notification_preferences.user_id' = any(covered), 'notification_preferences should cascade';
  assert 'walkthrough_progress.user_id' = any(covered), 'walkthrough_progress should cascade';
  assert 'ai_usage.user_id' = any(covered), 'ai_usage should cascade';

  -- Every listed column must still exist, so the lists cannot rot.
  foreach name in array handled || kept || not_account loop
    if not exists (
      select 1 from information_schema.columns
      where table_schema = 'public'
        and table_name = split_part(name, '.', 1)
        and column_name = split_part(name, '.', 2)
    ) then
      stale := stale || name;
    end if;
  end loop;
  assert cardinality(stale) = 0, format('listed columns that no longer exist: %s', array_to_string(stale, ', '));
end $$;

-- A real cascade, end to end: deleting a profile removes a row keyed only
-- by a cascading foreign key (season_cards is not touched by delete-account).
do $$
begin
  insert into public.profiles (id) values ('acct_delete_cov_probe');
  insert into public.season_cards (user_id, card) values ('acct_delete_cov_probe', '{}');
  delete from public.profiles where id = 'acct_delete_cov_probe';
  assert not exists (select 1 from public.season_cards where user_id = 'acct_delete_cov_probe'),
    'season_cards row survived its profile';
end $$;

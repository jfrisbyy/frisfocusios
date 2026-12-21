-- Messages and proofs are participant-only (REQ-363, VISION.md §22-23).
-- s sends r a proof; t is a third user (a friend of both, so friendship
-- grants nothing extra). Only s and r read the row and the proofs object.
insert into public.profiles (id, name) values ('dm-r', 'R'), ('dm-s', 'S'), ('dm-t', 'T');
insert into public.friendships (user_a, user_b) values ('dm-r', 'dm-s'), ('dm-r', 'dm-t'), ('dm-s', 'dm-t');

do $$
declare
  path text := 'dm-r/dm-s/proof-1.jpg';
  n int;
begin
  -- The sender uploads the proof bytes and sends the message, as the app does.
  perform public._test_as('dm-s');
  insert into storage.objects (bucket_id, name, owner_id) values ('proofs', path, 'dm-s');
  insert into public.direct_messages (sender_id, recipient_id, kind, media_path, media_kind)
    values ('dm-s', 'dm-r', 'proof', path, 'photo');
  insert into public.direct_messages (sender_id, recipient_id, body) values ('dm-s', 'dm-r', 'look');
  assert (select count(*) from public.direct_messages) = 2, 'sender cannot read own messages';
  assert exists (select 1 from storage.objects where bucket_id = 'proofs' and name = path), 'sender cannot read the proof object';
  reset role;

  perform public._test_as('dm-r');
  assert (select count(*) from public.direct_messages) = 2, 'recipient cannot read the messages';
  assert exists (select 1 from storage.objects where bucket_id = 'proofs' and name = path), 'recipient cannot read the proof object';
  update public.direct_messages set read_at = now() where recipient_id = 'dm-r';
  get diagnostics n = row_count; assert n = 2, 'recipient cannot mark messages read';
  reset role;

  -- A third user sees nothing and changes nothing.
  perform public._test_as('dm-t');
  assert not exists (select 1 from public.direct_messages), 'a third user read the thread';
  assert not exists (select 1 from storage.objects where bucket_id = 'proofs'), 'a third user read the proofs bucket';
  update public.direct_messages set read_at = null;
  get diagnostics n = row_count; assert n = 0, 'a third user updated a message';
  delete from public.direct_messages;
  get diagnostics n = row_count; assert n = 0, 'a third user deleted a message';
  delete from storage.objects where bucket_id = 'proofs';
  get diagnostics n = row_count; assert n = 0, 'a third user deleted the proof object';
  begin
    insert into public.direct_messages (sender_id, recipient_id, body) values ('dm-s', 'dm-r', 'forged');
    assert false, 'a third user sent a message as the sender';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('proofs', 'dm-r/dm-s/forged.jpg', 'dm-t');
    assert false, 'a third user uploaded into the pair''s proofs folder';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- Anon sees nothing either.
  perform public._test_as(null);
  assert not exists (select 1 from public.direct_messages), 'anon read messages';
  assert not exists (select 1 from storage.objects where bucket_id = 'proofs'), 'anon read the proofs bucket';
  reset role;

  -- The recipient cannot rewrite who sent it.
  perform public._test_as('dm-r');
  begin
    update public.direct_messages set recipient_id = 'dm-t' where recipient_id = 'dm-r';
    get diagnostics n = row_count;
    assert n = 0, 'recipient re-addressed a message to a third user';
  exception when insufficient_privilege then null;
  end;
  reset role;

  assert (select count(*) from public.direct_messages where read_at is not null) = 2, 'messages changed under the third user';
  assert (select count(*) from storage.objects where bucket_id = 'proofs') = 1, 'proof objects changed';
end $$;

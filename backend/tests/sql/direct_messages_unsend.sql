-- Unsend (REQ-216, VISION.md §19): the sender deletes their own message
-- and it is gone for both people; the recipient (or anyone else) cannot
-- delete the sender's message.
insert into public.profiles (id, name) values ('un-s', 'S'), ('un-r', 'R'), ('un-t', 'T');
insert into public.friendships (user_a, user_b) values ('un-r', 'un-s'), ('un-r', 'un-t'), ('un-s', 'un-t');

do $$
declare
  note_id uuid;
  proof_id uuid;
  reply_id uuid;
  path text := 'un-r/un-s/proof-1.jpg';
  n int;
begin
  -- s sends a note and a proof; r replies.
  perform public._test_as('un-s');
  insert into storage.objects (bucket_id, name, owner_id) values ('proofs', path, 'un-s');
  insert into public.direct_messages (sender_id, recipient_id, body) values ('un-s', 'un-r', 'oops') returning id into note_id;
  insert into public.direct_messages (sender_id, recipient_id, kind, media_path, media_kind)
    values ('un-s', 'un-r', 'proof', path, 'photo') returning id into proof_id;
  reset role;
  perform public._test_as('un-r');
  insert into public.direct_messages (sender_id, recipient_id, body) values ('un-r', 'un-s', 'ha') returning id into reply_id;
  reset role;

  -- The recipient cannot delete the sender's messages (or their media).
  perform public._test_as('un-r');
  delete from public.direct_messages where id in (note_id, proof_id);
  get diagnostics n = row_count; assert n = 0, 'the recipient deleted the sender''s message';
  delete from storage.objects where bucket_id = 'proofs' and name = path;
  get diagnostics n = row_count; assert n = 0, 'the recipient deleted the sender''s proof media';
  assert (select count(*) from public.direct_messages) = 3, 'the recipient lost sight of the thread';
  reset role;

  -- Nor can a third user.
  perform public._test_as('un-t');
  delete from public.direct_messages where id in (note_id, proof_id, reply_id);
  get diagnostics n = row_count; assert n = 0, 'a third user deleted a message';
  reset role;

  -- The sender cannot delete the recipient's reply.
  perform public._test_as('un-s');
  delete from public.direct_messages where id = reply_id;
  get diagnostics n = row_count; assert n = 0, 'the sender deleted the other person''s message';

  -- The sender unsends the note and the proof (and its media), as the app does.
  delete from public.direct_messages where id = note_id and sender_id = 'un-s';
  get diagnostics n = row_count; assert n = 1, 'the sender could not unsend a note';
  delete from public.direct_messages where id = proof_id and sender_id = 'un-s';
  get diagnostics n = row_count; assert n = 1, 'the sender could not unsend a proof';
  delete from storage.objects where bucket_id = 'proofs' and name = path;
  get diagnostics n = row_count; assert n = 1, 'the sender could not remove the unsent proof''s media';
  assert (select count(*) from public.direct_messages) = 1, 'unsent messages still show for the sender';
  reset role;

  -- Gone for the recipient too: only their own reply is left.
  perform public._test_as('un-r');
  assert (select count(*) from public.direct_messages) = 1, 'unsent messages still show for the recipient';
  assert (select id from public.direct_messages) = reply_id, 'the wrong message survived';
  assert not exists (select 1 from storage.objects where bucket_id = 'proofs' and name = path), 'the unsent proof''s media is still readable';
  reset role;

  assert (select count(*) from public.direct_messages) = 1, 'the unsend did not reach the table';
end $$;

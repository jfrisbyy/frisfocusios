-- A proof's media can only be removed by the person who sent it
-- (REQ-216, VISION.md §19: the recipient cannot delete the sender's
-- message). The original policy let either participant delete anything
-- in the pair's folder, so a recipient could erase a proof's media out
-- from under a message that still exists. Now a participant may delete
-- an object only while no message from someone else still points at it:
-- the sender unsends (row first, then media) and cleans up; a failed
-- upload with no message stays removable by the pair; the recipient can
-- never touch media a live message of the sender's uses.

drop policy if exists "Proof participants can delete" on storage.objects;
create policy "Proof participants can delete"
  on storage.objects for delete
  using (
    bucket_id = 'proofs'
    and (
      (storage.foldername(name))[1] = public.user_id()
      or (storage.foldername(name))[2] = public.user_id()
    )
    and not exists (
      select 1 from public.direct_messages m
      where m.media_path = storage.objects.name
        and m.sender_id <> public.user_id()
    )
  );

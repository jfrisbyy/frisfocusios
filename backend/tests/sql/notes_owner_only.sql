-- notes, note_folders and note-media objects are owner-only; the note-media bucket
-- takes only image/audio/video up to 100 MB (REQ-335).
insert into public.profiles (id, name) values ('nt-a', 'A'), ('nt-b', 'B');
insert into public.note_folders (id, user_id, name) values ('00000000-0000-0000-0000-0000000f00b1', 'nt-b', 'B folder');
insert into public.notes (id, user_id, body, folder_id)
  values ('00000000-0000-0000-0000-0000000000b1', 'nt-b', 'secret', '00000000-0000-0000-0000-0000000f00b1');
insert into storage.objects (bucket_id, name, owner_id) values ('note-media', 'nt-b/memo.m4a', 'nt-b');
do $$
declare n int;
begin
  -- Bucket limits.
  assert (select file_size_limit from storage.buckets where id = 'note-media') = 100 * 1024 * 1024,
    'note-media size limit is not 100 MB';
  assert (select array(select unnest(allowed_mime_types) order by 1) from storage.buckets where id = 'note-media')
       = array['audio/*', 'image/*', 'video/*'], 'note-media mime types are not image/audio/video';
  assert (select public from storage.buckets where id = 'note-media') = false, 'note-media bucket is public';

  perform public._test_as(null);
  begin
    assert (select count(*) from public.notes) = 0, 'anon sees notes';
    assert (select count(*) from public.note_folders) = 0, 'anon sees note folders';
  exception when insufficient_privilege then null;
  end;
  assert (select count(*) from storage.objects where bucket_id = 'note-media') = 0, 'anon sees note media';
  reset role;

  perform public._test_as('nt-a');
  assert (select count(*) from public.notes) = 0, 'A sees B''s notes';
  assert (select count(*) from public.note_folders) = 0, 'A sees B''s folders';
  assert (select count(*) from storage.objects where bucket_id = 'note-media') = 0, 'A sees B''s note media';

  update public.notes set body = 'hacked' where user_id = 'nt-b';
  get diagnostics n = row_count; assert n = 0, 'A updated B''s note';
  delete from public.notes where user_id = 'nt-b';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s note';
  update public.note_folders set name = 'hacked' where user_id = 'nt-b';
  get diagnostics n = row_count; assert n = 0, 'A renamed B''s folder';
  delete from public.note_folders where user_id = 'nt-b';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s folder';
  begin
    insert into public.notes (id, user_id, body) values (gen_random_uuid(), 'nt-b', 'planted');
    assert false, 'A inserted a note as B';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.note_folders (id, user_id, name) values (gen_random_uuid(), 'nt-b', 'planted');
    assert false, 'A inserted a folder as B';
  exception when insufficient_privilege then null;
  end;

  update storage.objects set name = 'nt-a/memo.m4a' where bucket_id = 'note-media' and name = 'nt-b/memo.m4a';
  get diagnostics n = row_count; assert n = 0, 'A moved B''s note media';
  delete from storage.objects where bucket_id = 'note-media' and name = 'nt-b/memo.m4a';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s note media';
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('note-media', 'nt-b/planted.jpg', 'nt-a');
    assert false, 'A uploaded into B''s note-media folder';
  exception when insufficient_privilege then null;
  end;

  -- Own rows work, and default to the caller.
  insert into public.note_folders (id, name) values ('00000000-0000-0000-0000-0000000f00a1', 'A folder');
  insert into public.notes (id, body, folder_id)
    values ('00000000-0000-0000-0000-0000000000a1', 'mine', '00000000-0000-0000-0000-0000000f00a1');
  insert into storage.objects (bucket_id, name, owner_id) values ('note-media', 'nt-a/photo.jpg', 'nt-a');
  assert (select user_id from public.notes) = 'nt-a', 'A''s note is not A''s';
  assert (select count(*) from public.note_folders) = 1, 'A cannot see own folder';
  assert (select count(*) from storage.objects where bucket_id = 'note-media') = 1, 'A cannot see own note media';
  begin
    update public.notes set user_id = 'nt-b' where id = '00000000-0000-0000-0000-0000000000a1';
    assert false, 'A gave own note to B';
  exception when insufficient_privilege then null;
  end;
  begin
    update storage.objects set name = 'nt-b/photo.jpg' where bucket_id = 'note-media' and name = 'nt-a/photo.jpg';
    assert false, 'A moved own note media into B''s folder';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as('nt-b');
  assert (select count(*) from public.notes) = 1 and (select body from public.notes) = 'secret', 'B''s note changed or A''s visible';
  assert (select count(*) from public.note_folders) = 1 and (select name from public.note_folders) = 'B folder', 'B''s folder changed';
  assert (select count(*) from storage.objects where bucket_id = 'note-media') = 1, 'B sees other than own note media';
  reset role;
  assert not exists (select 1 from storage.objects where name = 'nt-b/planted.jpg'), 'planted object exists';
end $$;

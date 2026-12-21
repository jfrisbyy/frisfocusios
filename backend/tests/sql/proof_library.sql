-- proof_library rows and proof-library bucket objects are owner-only (REQ-226).
insert into public.profiles (id, name) values ('pl-a', 'A'), ('pl-b', 'B');
insert into public.proof_library (id, user_id, captured_at, kind, media_path)
  values ('00000000-0000-0000-0000-00000000b001', 'pl-b', now(), 'photo', 'pl-b/one.jpg');
insert into storage.objects (bucket_id, name, owner_id) values ('proof-library', 'pl-b/one.jpg', 'pl-b');
do $$
declare n int;
begin
  -- Anonymous callers see nothing.
  perform public._test_as(null);
  begin
    assert (select count(*) from public.proof_library) = 0, 'anon sees proof_library rows';
  exception when insufficient_privilege then null;
  end;
  assert (select count(*) from storage.objects where bucket_id = 'proof-library') = 0, 'anon sees library objects';
  reset role;

  perform public._test_as('pl-a');
  assert (select count(*) from public.proof_library) = 0, 'A sees B''s library rows';
  assert (select count(*) from storage.objects where bucket_id = 'proof-library') = 0, 'A sees B''s library objects';

  update public.proof_library set caption = 'hacked' where user_id = 'pl-b';
  get diagnostics n = row_count; assert n = 0, 'A updated B''s library row';
  delete from public.proof_library where user_id = 'pl-b';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s library row';
  begin
    insert into public.proof_library (user_id, captured_at, kind) values ('pl-b', now(), 'photo');
    assert false, 'A inserted a library row as B';
  exception when insufficient_privilege then null;
  end;
  update storage.objects set name = 'pl-a/stolen.jpg' where bucket_id = 'proof-library' and name = 'pl-b/one.jpg';
  get diagnostics n = row_count; assert n = 0, 'A renamed B''s library object';
  delete from storage.objects where bucket_id = 'proof-library' and name = 'pl-b/one.jpg';
  get diagnostics n = row_count; assert n = 0, 'A deleted B''s library object';
  begin
    insert into storage.objects (bucket_id, name, owner_id) values ('proof-library', 'pl-b/planted.jpg', 'pl-a');
    assert false, 'A uploaded into B''s library folder';
  exception when insufficient_privilege then null;
  end;

  -- Own rows and objects work.
  insert into public.proof_library (id, user_id, captured_at, kind, media_path)
    values ('00000000-0000-0000-0000-00000000a001', 'pl-a', now(), 'video', 'pl-a/mine.mov');
  insert into storage.objects (bucket_id, name, owner_id) values ('proof-library', 'pl-a/mine.mov', 'pl-a');
  assert (select count(*) from public.proof_library) = 1, 'A cannot see own library row';
  assert (select count(*) from storage.objects where bucket_id = 'proof-library') = 1, 'A cannot see own library object';
  update public.proof_library set caption = 'mine' where id = '00000000-0000-0000-0000-00000000a001';
  get diagnostics n = row_count; assert n = 1, 'A cannot update own library row';
  begin
    update public.proof_library set user_id = 'pl-b' where id = '00000000-0000-0000-0000-00000000a001';
    assert false, 'A gave own library row to B';
  exception when insufficient_privilege then null;
  end;
  reset role;

  perform public._test_as('pl-b');
  assert (select count(*) from public.proof_library) = 1, 'B sees other than own library row';
  assert (select user_id from public.proof_library) = 'pl-b', 'B sees A''s row';
  assert (select count(*) from storage.objects where bucket_id = 'proof-library') = 1, 'B sees other than own object';
  reset role;

  assert (select caption from public.proof_library where user_id = 'pl-b') is null, 'B''s row changed';
  assert exists (select 1 from storage.objects where bucket_id = 'proof-library' and name = 'pl-b/one.jpg'), 'B''s object changed';
  assert not exists (select 1 from storage.objects where name = 'pl-b/planted.jpg'), 'planted object exists';
end $$;

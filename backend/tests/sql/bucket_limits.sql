-- Storage buckets carry the agreed size and type limits (REQ-287).
do $$
declare r record; mb bigint := 1024 * 1024;
begin
  for r in select * from (values
      ('avatars', 10 * mb, array['image/*']),
      ('proofs', 200 * mb, array['image/*','video/*']),
      ('stories', 200 * mb, array['image/*','video/*']),
      ('golden-hour', 200 * mb, array['image/*','video/*']),
      ('proof-library', 200 * mb, array['image/*','video/*']),
      ('note-media', 100 * mb, array['image/*','audio/*','video/*'])) v(id, lim, mimes)
  loop
    assert exists (select 1 from storage.buckets b where b.id = r.id), format('bucket %s missing', r.id);
    assert (select file_size_limit from storage.buckets where id = r.id) = r.lim,
      format('%s size limit is %s', r.id, (select file_size_limit from storage.buckets where id = r.id));
    assert (select array(select unnest(allowed_mime_types) order by 1) from storage.buckets where id = r.id)
         = (select array(select unnest(r.mimes) order by 1)),
      format('%s mime types are %s', r.id, (select allowed_mime_types from storage.buckets where id = r.id));
  end loop;
end $$;

insert into storage.buckets (id, name, public)
values ('golden-hour', 'golden-hour', false)
on conflict (id) do nothing;

create policy "Golden hour members read media" on storage.objects
  for select using (
    bucket_id = 'golden-hour'
    and is_circle_member(((storage.foldername(name))[1])::uuid)
  );

create policy "Golden hour members upload media" on storage.objects
  for insert with check (
    bucket_id = 'golden-hour'
    and is_circle_member(((storage.foldername(name))[1])::uuid)
  );
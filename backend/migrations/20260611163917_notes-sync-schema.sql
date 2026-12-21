create table if not exists public.note_folders (
  id uuid primary key,
  user_id text not null default user_id(),
  name text not null,
  color_key text not null default 'purple',
  updated_at timestamptz not null default now()
);
alter table public.note_folders enable row level security;
drop policy if exists "note_folders_own" on public.note_folders;
create policy "note_folders_own" on public.note_folders
  for all using (user_id = user_id()) with check (user_id = user_id());

create table if not exists public.notes (
  id uuid primary key,
  user_id text not null default user_id(),
  body text,
  label text,
  folder_id uuid,
  is_pinned boolean not null default false,
  tags text[] not null default '{}',
  voice_memos jsonb not null default '[]'::jsonb,
  photos jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists notes_user_idx on public.notes(user_id);
alter table public.notes enable row level security;
drop policy if exists "notes_own" on public.notes;
create policy "notes_own" on public.notes
  for all using (user_id = user_id()) with check (user_id = user_id());

insert into storage.buckets (id, name, public)
values ('note-media', 'note-media', false)
on conflict (id) do nothing;

drop policy if exists "note_media_select" on storage.objects;
create policy "note_media_select" on storage.objects
  for select using (bucket_id = 'note-media' and (storage.foldername(name))[1] = user_id());
drop policy if exists "note_media_insert" on storage.objects;
create policy "note_media_insert" on storage.objects
  for insert with check (bucket_id = 'note-media' and (storage.foldername(name))[1] = user_id());
drop policy if exists "note_media_update" on storage.objects;
create policy "note_media_update" on storage.objects
  for update using (bucket_id = 'note-media' and (storage.foldername(name))[1] = user_id());
drop policy if exists "note_media_delete" on storage.objects;
create policy "note_media_delete" on storage.objects
  for delete using (bucket_id = 'note-media' and (storage.foldername(name))[1] = user_id());
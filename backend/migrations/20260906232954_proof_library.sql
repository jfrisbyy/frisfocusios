-- The proof library: everything you ever captured, kept forever.
--
-- Today's library is on-device only (files in Documents) and links to
-- tasks by NAME — `ProofLibraryItem.pinnedLabels` is an array of
-- human-readable strings captured at save time. That is why "show me the
-- proofs for this milestone" cannot be answered: the relationship is a
-- display label, not a reference. This table stores real ids.
--
-- ITS OWN BUCKET, ITS OWN COPY. The library must never point at objects
-- in the `stories` bucket: `stories-sweep` deletes those 25 hours after
-- posting, which is a promise the app makes out loud. Your copy is
-- yours and persists; the shared copy still expires exactly as promised.
--
-- Private to its owner. There is no policy granting anyone else read
-- access, and none should ever be added — a friend seeing your library
-- is a different feature with a different consent model.

create table if not exists public.proof_library (
  id uuid primary key default gen_random_uuid(),
  user_id text not null references public.profiles(id) on delete cascade,
  -- When the proof was taken, which is not when the row was written:
  -- captures are saved locally first and upload later on Wi-Fi.
  captured_at timestamptz not null,
  created_at timestamptz not null default now(),
  kind text not null check (kind in ('photo', 'video')),
  -- Path inside the private `proof-library` bucket. Null while the row
  -- exists locally but the bytes have not been uploaded yet.
  media_path text,
  duration double precision,
  caption text,
  -- Real references, the whole point of this table. All nullable: a
  -- proof need not be about anything in particular.
  task_id uuid,
  todo_id uuid,
  milestone_id uuid,
  note_id uuid,
  -- Where this proof was shared, if anywhere. Purely descriptive — the
  -- library keeps its copy regardless of what happened to the shared
  -- one. 'self' means it was never shared.
  shared_to text[] not null default '{}'
);

create index if not exists proof_library_user_captured_idx
  on public.proof_library (user_id, captured_at desc);
-- The filters the library screen offers, one index each.
create index if not exists proof_library_task_idx on public.proof_library (task_id) where task_id is not null;
create index if not exists proof_library_todo_idx on public.proof_library (todo_id) where todo_id is not null;
create index if not exists proof_library_milestone_idx on public.proof_library (milestone_id) where milestone_id is not null;
create index if not exists proof_library_note_idx on public.proof_library (note_id) where note_id is not null;

alter table public.proof_library enable row level security;

drop policy if exists "Own proof library only" on public.proof_library;
create policy "Own proof library only"
  on public.proof_library
  for all
  to authenticated
  using (user_id = user_id())
  with check (user_id = user_id());

-- Supabase's default privileges hand ALL on a new public table to anon
-- and authenticated. Take it back and grant only what the owner needs.
revoke all on public.proof_library from anon, authenticated, public;
grant select, insert, update, delete on public.proof_library to authenticated;
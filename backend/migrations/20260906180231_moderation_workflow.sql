alter table public.reports
  add column if not exists status text not null default 'open',
  add column if not exists reviewed_at timestamptz,
  add column if not exists reviewer_id text,
  add column if not exists reviewer_note text;

alter table public.reports
  drop constraint if exists reports_status_valid;
alter table public.reports
  add constraint reports_status_valid
  check (status in ('open', 'actioned', 'dismissed'));

create index if not exists reports_open_idx
  on public.reports (status, created_at)
  where status = 'open';

create table if not exists public.moderation_actions (
  id bigint generated always as identity primary key,
  report_id uuid references public.reports(id) on delete set null,
  moderator_id text not null,
  action text not null,
  subject_user_id text,
  note text,
  created_at timestamptz not null default now()
);

alter table public.moderation_actions enable row level security;

create index if not exists moderation_actions_subject_idx
  on public.moderation_actions (subject_user_id, created_at desc);
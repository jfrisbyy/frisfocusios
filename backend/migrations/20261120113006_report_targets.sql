-- Rationale: backend/migrations/20261120000110_report_targets.sql
alter table public.reports
  add column if not exists golden_hour_post_id uuid,
  add column if not exists circle_id uuid;
alter table public.reports
  drop constraint if exists reports_golden_hour_post_id_fkey,
  add constraint reports_golden_hour_post_id_fkey
    foreign key (golden_hour_post_id) references public.golden_hour_posts(id) on delete set null;
alter table public.reports
  drop constraint if exists reports_circle_id_fkey,
  add constraint reports_circle_id_fkey
    foreign key (circle_id) references public.circles(id) on delete set null;
create index if not exists reports_golden_hour_post_id_idx
  on public.reports (golden_hour_post_id)
  where golden_hour_post_id is not null;
create index if not exists reports_circle_id_idx
  on public.reports (circle_id)
  where circle_id is not null;
create index if not exists reports_open_story_post_idx
  on public.reports (story_post_id)
  where status = 'open' and story_post_id is not null;
alter table public.moderation_actions
  add column if not exists target_kind text,
  add column if not exists target_id text;
-- A new report is always open (REQ-246, VISION.md §23). The insert policy only
-- checked who was filing, so a client could write a report that was already
-- "actioned" or "dismissed" and skip the moderator queue. The review columns
-- belong to the moderation function (service role); a reporter files a report
-- with none of them set.
drop policy if exists "Create my reports" on public.reports;
create policy "Create my reports" on public.reports for insert
  with check (
    reporter_id = user_id()
    and status = 'open'
    and reviewed_at is null
    and reviewer_id is null
    and reviewer_note is null
  );

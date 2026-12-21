-- Rationale: backend/migrations/20261120000111_focus_shared_tasks.sql
create table if not exists public.focus_shared_tasks (
  id uuid primary key default gen_random_uuid(),
  block_id uuid not null references public.focus_blocks(id) on delete cascade,
  user_id text not null references public.profiles(id) on delete cascade,
  task_id uuid not null,
  title text not null,
  done boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists focus_shared_tasks_block_user_idx
  on public.focus_shared_tasks (block_id, user_id);
create index if not exists focus_shared_tasks_user_id_idx
  on public.focus_shared_tasks (user_id);
alter table public.focus_shared_tasks enable row level security;
drop policy if exists "Block members read shared tasks" on public.focus_shared_tasks;
create policy "Block members read shared tasks" on public.focus_shared_tasks
  for select
  using (public.in_focus_block(block_id));
drop policy if exists "Publish my shared tasks" on public.focus_shared_tasks;
create policy "Publish my shared tasks" on public.focus_shared_tasks
  for insert
  with check (user_id = public.user_id() and public.in_focus_block(block_id));
drop policy if exists "Update my shared tasks" on public.focus_shared_tasks;
create policy "Update my shared tasks" on public.focus_shared_tasks
  for update
  using (user_id = public.user_id())
  with check (user_id = public.user_id() and public.in_focus_block(block_id));
drop policy if exists "Remove my shared tasks" on public.focus_shared_tasks;
create policy "Remove my shared tasks" on public.focus_shared_tasks
  for delete
  using (user_id = public.user_id());
revoke all on public.focus_shared_tasks from anon;
grant select, insert, update, delete on public.focus_shared_tasks to authenticated;
grant all on public.focus_shared_tasks to service_role;
create or replace function public.touch_focus_participant_for_shared_tasks()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  update public.focus_participants fp
     set updated_at = now()
    from (select distinct block_id, user_id from changed_rows) c
   where fp.block_id = c.block_id
     and fp.user_id = c.user_id;
  return null;
end;
$function$;
revoke execute on function public.touch_focus_participant_for_shared_tasks() from public;
revoke execute on function public.touch_focus_participant_for_shared_tasks() from anon;
revoke execute on function public.touch_focus_participant_for_shared_tasks() from authenticated;
drop trigger if exists focus_shared_tasks_touch_ins on public.focus_shared_tasks;
create trigger focus_shared_tasks_touch_ins
  after insert on public.focus_shared_tasks
  referencing new table as changed_rows
  for each statement
  execute function public.touch_focus_participant_for_shared_tasks();
drop trigger if exists focus_shared_tasks_touch_upd on public.focus_shared_tasks;
create trigger focus_shared_tasks_touch_upd
  after update on public.focus_shared_tasks
  referencing new table as changed_rows
  for each statement
  execute function public.touch_focus_participant_for_shared_tasks();
drop trigger if exists focus_shared_tasks_touch_del on public.focus_shared_tasks;
create trigger focus_shared_tasks_touch_del
  after delete on public.focus_shared_tasks
  referencing old table as changed_rows
  for each statement
  execute function public.touch_focus_participant_for_shared_tasks();
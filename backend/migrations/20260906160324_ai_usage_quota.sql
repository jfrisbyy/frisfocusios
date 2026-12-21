create table if not exists public.ai_usage (
  id bigint generated always as identity primary key,
  user_id text not null,
  fn text not null,
  created_at timestamptz not null default now()
);

create index if not exists ai_usage_lookup
  on public.ai_usage (user_id, fn, created_at desc);

create index if not exists ai_usage_created_at
  on public.ai_usage (created_at);

alter table public.ai_usage enable row level security;

create or replace function public.prune_ai_usage()
returns void
language sql
security definer
set search_path to 'public'
as $function$
  delete from public.ai_usage where created_at < now() - interval '3 days';
$function$;

revoke execute on function public.prune_ai_usage() from public;
revoke execute on function public.prune_ai_usage() from anon;
revoke execute on function public.prune_ai_usage() from authenticated;
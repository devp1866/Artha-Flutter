-- Phase 3: Atomic daily rate limiting for generate-insights Edge Function
-- Creates a new table `public.ai_usage_daily` with RLS enabled and an atomic
-- `public.consume_ai_quota(...)` RPC executable only by `service_role`.
--
-- Rollback: supabase/rollbacks/20261223000003_ai_rate_limit_rollback.sql

begin;

create table if not exists public.ai_usage_daily (
  user_id uuid not null references auth.users(id) on delete cascade,
  usage_date date not null default current_date,
  request_count integer not null default 0 check (request_count >= 0),
  updated_at timestamptz default now(),
  primary key (user_id, usage_date)
);

alter table public.ai_usage_daily enable row level security;

-- Users can inspect only their own daily usage counter (writes go via service_role RPC).
do $$
begin
  if not exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'ai_usage_daily'
      and policyname = 'Users can view own AI usage'
  ) then
    create policy "Users can view own AI usage"
      on public.ai_usage_daily
      for select
      to authenticated
      using ((select auth.uid()) = user_id);
  end if;
end;
$$;

-- Atomic check-and-increment helper called only by the generate-insights Edge Function.
create or replace function public.consume_ai_quota(
  p_user_id uuid,
  p_daily_limit integer default 10
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
  v_today date := (now() at time zone 'utc')::date;
begin
  if p_user_id is null or p_daily_limit <= 0 then
    return jsonb_build_object('allowed', false, 'count', 0, 'limit', greatest(p_daily_limit, 0));
  end if;

  insert into public.ai_usage_daily (user_id, usage_date, request_count, updated_at)
  values (p_user_id, v_today, 1, now())
  on conflict (user_id, usage_date) do update
    set request_count = public.ai_usage_daily.request_count + 1,
        updated_at = now()
  where public.ai_usage_daily.request_count < p_daily_limit
  returning request_count into v_count;

  if not found then
    select request_count
      into v_count
      from public.ai_usage_daily
     where user_id = p_user_id
       and usage_date = v_today;

    return jsonb_build_object(
      'allowed', false,
      'count', coalesce(v_count, p_daily_limit),
      'limit', p_daily_limit
    );
  end if;

  return jsonb_build_object(
    'allowed', true,
    'count', v_count,
    'limit', p_daily_limit
  );
end;
$$;

revoke all on function public.consume_ai_quota(uuid, integer) from public;
revoke all on function public.consume_ai_quota(uuid, integer) from anon, authenticated;
grant execute on function public.consume_ai_quota(uuid, integer) to service_role;

commit;

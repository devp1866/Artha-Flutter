-- Phase 3 (Step 2 of 2): Enforce MFA (aal2) on all remaining user tables
-- Run ONLY AFTER 20261223000004_aal2_step1_expenses.sql has been applied
-- and verified with both non-MFA and MFA test accounts.
--
-- Rollback: supabase/rollbacks/20261223000005_aal2_step2_remaining_tables_rollback.sql

begin;

-- Ensure helper exists (idempotent with 20261223000004) so policies never
-- require granting SELECT on auth.mfa_factors to authenticated.
create or replace function public.user_satisfies_aal2()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and (
      coalesce((select auth.jwt()->>'aal'), '') = 'aal2'
      or not exists (
        select 1
        from auth.mfa_factors
        where user_id = (select auth.uid())
          and status = 'verified'
      )
    );
$$;

revoke all on function public.user_satisfies_aal2() from public, anon;
grant execute on function public.user_satisfies_aal2() to authenticated;

do $$
declare
  t text;
  check_expr text := '(select public.user_satisfies_aal2())';
begin
  foreach t in array array[
    'expense_tags',
    'tags',
    'categories',
    'budgets',
    'subscriptions',
    'recurring_expenses',
    'ledger_people',
    'ledger_entries',
    'ledger_reminders',
    'import_jobs',
    'insights_cache',
    'profiles',
    'user_entitlements',
    'ai_usage_daily'
  ]
  loop
    if to_regclass('public.' || t) is not null
       and not exists (
         select 1
         from pg_policies
         where schemaname = 'public'
           and tablename = t
           and policyname = 'require_aal2_if_enrolled'
       ) then
      if t in ('user_entitlements', 'ai_usage_daily') then
        -- Read-only tables for authenticated clients
        execute format(
          'create policy "require_aal2_if_enrolled" on public.%I as restrictive for select to authenticated using (%s)',
          t,
          check_expr
        );
      else
        execute format(
          'create policy "require_aal2_if_enrolled" on public.%I as restrictive to authenticated using (%s) with check (%s)',
          t,
          check_expr,
          check_expr
        );
      end if;
    end if;
  end loop;
end;
$$;

commit;

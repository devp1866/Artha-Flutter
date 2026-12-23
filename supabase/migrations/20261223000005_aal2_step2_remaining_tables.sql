-- Phase 3 (Step 2 of 2): Enforce MFA (aal2) on all remaining user tables
-- Run ONLY AFTER 20261223000004_aal2_step1_expenses.sql has been applied
-- and verified with both non-MFA and MFA test accounts.
--
-- Rollback: supabase/rollbacks/20261223000005_aal2_step2_remaining_tables_rollback.sql

begin;

do $$
declare
  t text;
  check_expr text := $expr$
    array[(select auth.jwt()->>'aal')] <@ (
      select case
        when count(id) > 0 then array['aal2']
        else array['aal1', 'aal2']
      end
      from auth.mfa_factors
      where (select auth.uid()) = user_id
        and status = 'verified'
    )
  $expr$;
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

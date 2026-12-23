-- Rollback for 20261223000005_aal2_step2_remaining_tables.sql

begin;

do $$
declare
  t text;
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
    if to_regclass('public.' || t) is not null then
      execute format('drop policy if exists "require_aal2_if_enrolled" on public.%I', t);
    end if;
  end loop;
end;
$$;

commit;

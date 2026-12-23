-- Rollback for 20261223000004_aal2_step1_expenses.sql

begin;

drop policy if exists "require_aal2_if_enrolled" on public.expenses;

-- Uncomment only after rolling back 20261223000005 and 20261223000006 policies:
-- drop function if exists public.user_satisfies_aal2();

commit;

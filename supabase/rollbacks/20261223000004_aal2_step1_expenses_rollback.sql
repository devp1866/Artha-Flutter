-- Rollback for 20261223000004_aal2_step1_expenses.sql

begin;

drop policy if exists "require_aal2_if_enrolled" on public.expenses;

commit;

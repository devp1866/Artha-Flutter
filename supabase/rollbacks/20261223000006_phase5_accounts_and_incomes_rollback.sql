-- Rollback for 20261223000006_phase5_accounts_and_incomes.sql
-- WARNING: Only run DROP TABLE lines if you have exported any rows in accounts/incomes
-- and genuinely want to revert Phase 5A/5B. Leaves existing v1 `save_expense_with_tags`
-- and all pre-existing expenses rows intact.

begin;

drop function if exists public.save_expense_with_tags_v2(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean, uuid
);

drop index if exists public.idx_expenses_user_account_date;
alter table public.expenses drop constraint if exists fk_expenses_user_account;
alter table public.expenses drop column if exists account_id;

drop trigger if exists trg_incomes_set_updated_at on public.incomes;
drop table if exists public.incomes;

drop trigger if exists trg_accounts_set_updated_at on public.accounts;
drop table if exists public.accounts;

commit;

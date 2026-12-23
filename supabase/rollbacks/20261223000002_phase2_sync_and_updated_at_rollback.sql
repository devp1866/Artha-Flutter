-- Rollback for 20261223000002_phase2_sync_and_updated_at.sql
-- Removes the RPC function, triggers, and pagination indexes added in Phase 2.
-- Note: Per project safety rules, the nullable `updated_at` columns are left
-- intact (dropping columns is forbidden on live data and they are harmless).

begin;

drop function if exists public.save_expense_with_tags(
  uuid, text, numeric, date, text, uuid, uuid[], timestamptz, boolean
);

drop trigger if exists trg_expenses_set_updated_at           on public.expenses;
drop trigger if exists trg_ledger_entries_set_updated_at     on public.ledger_entries;
drop trigger if exists trg_ledger_people_set_updated_at      on public.ledger_people;
drop trigger if exists trg_categories_set_updated_at         on public.categories;
drop trigger if exists trg_tags_set_updated_at               on public.tags;
drop trigger if exists trg_budgets_set_updated_at            on public.budgets;
drop trigger if exists trg_recurring_expenses_set_updated_at on public.recurring_expenses;
drop trigger if exists trg_subscriptions_set_updated_at      on public.subscriptions;
drop trigger if exists trg_profiles_set_updated_at           on public.profiles;

drop function if exists public.set_updated_at();

drop index if exists public.idx_expenses_user_date_id;
drop index if exists public.idx_ledger_entries_user_date_id;

commit;

-- Rollback for: supabase/migrations/20261223000001_reconcile_schema_drift.sql
--
-- ONLY run this on your live database if you just ran 20261223000001_reconcile_schema_drift.sql
-- and need to undo it before any data is written to public.ledger_reminders.
--
-- This script aborts safely if public.ledger_reminders already contains any rows.
-- It does NOT touch recurring_expenses.next_date or import_jobs.row_count (which already
-- existed on your live database before Phase 0).

begin;

do $$
begin
    if to_regclass('public.ledger_reminders') is not null then
        if exists (select 1 from public.ledger_reminders limit 1) then
            raise exception 'Aborting rollback: public.ledger_reminders contains rows.';
        end if;
    end if;
end $$;

drop index if exists public.idx_import_jobs_user_created;
drop index if exists public.idx_categories_user_id;
drop index if exists public.idx_ledger_reminders_user_remind_at;
drop index if exists public.idx_ledger_entries_user_person_date;
drop index if exists public.idx_subscriptions_user_renewal;
drop index if exists public.idx_recurring_expenses_user_next_date;
drop index if exists public.idx_expenses_user_import_job;
drop index if exists public.idx_expenses_user_date;

drop table if exists public.ledger_reminders;

alter table public.recurring_expenses
    drop column if exists is_active;

notify pgrst, 'reload schema';

commit;

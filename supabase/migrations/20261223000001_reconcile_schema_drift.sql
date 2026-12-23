-- Artha Phase 0: Reconcile Schema Drift (Additive Only)
-- Version: 20261223000001
--
-- Safe on BOTH your live database and an empty database built from earlier migrations.
-- Does NOT drop tables/columns, delete rows, change column types, or rename anything.
--
-- What this changes on your live database:
--   1. Adds nullable column recurring_expenses.is_active (default true) so pause/resume
--      and creating/editing recurring expenses work with the current app.
--   2. Creates public.ledger_reminders with RLS and ownership policies (missing on live).
--   3. Adds missing query indexes for faster loading.
--   4. Reloads the PostgREST schema cache so the app sees the new column/table immediately.
--
-- What this also repairs on a migration-only database (no-op on live):
--   - Adds recurring_expenses.next_date, backfills from start_date, relaxes NOT NULL
--     on start_date and category_id so the current app can insert/update rows.
--   - Adds import_jobs.row_count and backfills from total_rows.
--
-- Matching rollback script:
--   supabase/rollbacks/20261223000001_reconcile_schema_drift_rollback.sql
--
-- REMINDER: Take a fresh CSV data export of your tables outside this repo BEFORE running.

begin;

-- 1. recurring_expenses: align live and migration-only databases with current app
alter table public.recurring_expenses
    add column if not exists is_active boolean default true;

alter table public.recurring_expenses
    add column if not exists next_date date;

do $$
begin
    -- Runs ONLY on migration-only DBs where start_date exists (no-op on live).
    if exists (
        select 1
        from information_schema.columns
        where table_schema = 'public'
          and table_name = 'recurring_expenses'
          and column_name = 'start_date'
    ) then
        update public.recurring_expenses
        set next_date = start_date
        where next_date is null;

        alter table public.recurring_expenses
            alter column start_date drop not null;
    end if;

    -- Runs ONLY if category_id is NOT NULL (no-op on live, where it is nullable).
    if exists (
        select 1
        from information_schema.columns
        where table_schema = 'public'
          and table_name = 'recurring_expenses'
          and column_name = 'category_id'
          and is_nullable = 'NO'
    ) then
        alter table public.recurring_expenses
            alter column category_id drop not null;
    end if;
end $$;

-- 2. import_jobs: align migration-only DBs with current app (no-op on live)
alter table public.import_jobs
    add column if not exists row_count integer;

do $$
begin
    if exists (
        select 1
        from information_schema.columns
        where table_schema = 'public'
          and table_name = 'import_jobs'
          and column_name = 'total_rows'
    ) then
        update public.import_jobs
        set row_count = total_rows
        where row_count is null;
    end if;
end $$;

-- 3. ledger_reminders: new table (confirmed absent on live) with RLS & ownership policies
create table if not exists public.ledger_reminders (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references auth.users(id) on delete cascade,
    entry_id uuid references public.ledger_entries(id) on delete cascade,
    person_id uuid references public.ledger_people(id) on delete cascade,
    title text not null,
    remind_at timestamp with time zone not null,
    is_done boolean not null default false,
    created_at timestamp with time zone not null default timezone('utc'::text, now())
);

alter table public.ledger_reminders enable row level security;

do $$
begin
    if not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users select own ledger reminders'
    ) and not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users can manage own ledger reminders'
    ) then
        create policy "Users select own ledger reminders"
            on public.ledger_reminders
            for select
            to authenticated
            using (auth.uid() = user_id);
    end if;

    if not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users insert own ledger reminders'
    ) and not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users can manage own ledger reminders'
    ) then
        create policy "Users insert own ledger reminders"
            on public.ledger_reminders
            for insert
            to authenticated
            with check (
                auth.uid() = user_id
                and (
                    entry_id is null
                    or exists (
                        select 1 from public.ledger_entries le
                        where le.id = ledger_reminders.entry_id
                          and le.user_id = auth.uid()
                    )
                )
                and (
                    person_id is null
                    or exists (
                        select 1 from public.ledger_people lp
                        where lp.id = ledger_reminders.person_id
                          and lp.user_id = auth.uid()
                    )
                )
            );
    end if;

    if not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users update own ledger reminders'
    ) and not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users can manage own ledger reminders'
    ) then
        create policy "Users update own ledger reminders"
            on public.ledger_reminders
            for update
            to authenticated
            using (auth.uid() = user_id)
            with check (
                auth.uid() = user_id
                and (
                    entry_id is null
                    or exists (
                        select 1 from public.ledger_entries le
                        where le.id = ledger_reminders.entry_id
                          and le.user_id = auth.uid()
                    )
                )
                and (
                    person_id is null
                    or exists (
                        select 1 from public.ledger_people lp
                        where lp.id = ledger_reminders.person_id
                          and lp.user_id = auth.uid()
                    )
                )
            );
    end if;

    if not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users delete own ledger reminders'
    ) and not exists (
        select 1 from pg_policies
        where schemaname = 'public'
          and tablename = 'ledger_reminders'
          and policyname = 'Users can manage own ledger reminders'
    ) then
        create policy "Users delete own ledger reminders"
            on public.ledger_reminders
            for delete
            to authenticated
            using (auth.uid() = user_id);
    end if;
end $$;

-- 4. Missing query indexes (safe, additive)
create index if not exists idx_expenses_user_date
    on public.expenses (user_id, expense_date desc);

create index if not exists idx_expenses_user_import_job
    on public.expenses (user_id, import_job_id)
    where import_job_id is not null;

create index if not exists idx_recurring_expenses_user_next_date
    on public.recurring_expenses (user_id, next_date);

create index if not exists idx_subscriptions_user_renewal
    on public.subscriptions (user_id, next_renewal_date);

create index if not exists idx_ledger_entries_user_person_date
    on public.ledger_entries (user_id, person_id, entry_date desc);

create index if not exists idx_ledger_reminders_user_remind_at
    on public.ledger_reminders (user_id, remind_at);

create index if not exists idx_categories_user_id
    on public.categories (user_id);

create index if not exists idx_import_jobs_user_created
    on public.import_jobs (user_id, created_at desc);

notify pgrst, 'reload schema';

commit;

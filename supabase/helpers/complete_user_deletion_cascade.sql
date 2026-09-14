-- Artha: Complete User Deletion Cascade
-- Run this in your Supabase SQL Editor to ensure all user data is automatically
-- deleted when a user is deleted from auth.users (either manually or via the Edge Function).

-- 1. Drop existing foreign keys that don't have cascade
ALTER TABLE public.categories DROP CONSTRAINT IF EXISTS categories_user_id_fkey;
ALTER TABLE public.expenses DROP CONSTRAINT IF EXISTS expenses_user_id_fkey;
ALTER TABLE public.budgets DROP CONSTRAINT IF EXISTS budgets_user_id_fkey;
ALTER TABLE public.recurring_expenses DROP CONSTRAINT IF EXISTS recurring_expenses_user_id_fkey;
ALTER TABLE public.import_jobs DROP CONSTRAINT IF EXISTS import_jobs_user_id_fkey;
ALTER TABLE public.subscriptions DROP CONSTRAINT IF EXISTS subscriptions_user_id_fkey;
ALTER TABLE public.tags DROP CONSTRAINT IF EXISTS tags_user_id_fkey;
ALTER TABLE public.ledger_people DROP CONSTRAINT IF EXISTS ledger_people_user_id_fkey;
ALTER TABLE public.ledger_entries DROP CONSTRAINT IF EXISTS ledger_entries_user_id_fkey;
ALTER TABLE public.insights_cache DROP CONSTRAINT IF EXISTS insights_cache_user_id_fkey;
ALTER TABLE public.user_entitlements DROP CONSTRAINT IF EXISTS user_entitlements_user_id_fkey;

-- 2. Add them back with ON DELETE CASCADE
ALTER TABLE public.categories 
  ADD CONSTRAINT categories_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.expenses 
  ADD CONSTRAINT expenses_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.budgets 
  ADD CONSTRAINT budgets_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.recurring_expenses 
  ADD CONSTRAINT recurring_expenses_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.import_jobs 
  ADD CONSTRAINT import_jobs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.subscriptions 
  ADD CONSTRAINT subscriptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.tags 
  ADD CONSTRAINT tags_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.ledger_people 
  ADD CONSTRAINT ledger_people_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.ledger_entries 
  ADD CONSTRAINT ledger_entries_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.insights_cache 
  ADD CONSTRAINT insights_cache_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.user_entitlements 
  ADD CONSTRAINT user_entitlements_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- Also ensure dependent tables cascade properly
ALTER TABLE public.expense_tags DROP CONSTRAINT IF EXISTS expense_tags_expense_id_fkey;
ALTER TABLE public.expense_tags 
  ADD CONSTRAINT expense_tags_expense_id_fkey FOREIGN KEY (expense_id) REFERENCES public.expenses(id) ON DELETE CASCADE;

ALTER TABLE public.ledger_entries DROP CONSTRAINT IF EXISTS ledger_entries_person_id_fkey;
ALTER TABLE public.ledger_entries 
  ADD CONSTRAINT ledger_entries_person_id_fkey FOREIGN KEY (person_id) REFERENCES public.ledger_people(id) ON DELETE CASCADE;

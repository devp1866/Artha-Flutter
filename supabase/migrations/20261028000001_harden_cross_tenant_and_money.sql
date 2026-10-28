-- Artha Migration: Hardening Cross-Tenant Integrity & High-Precision Money
-- Version: 20261028000001

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ─────────────────────────────────────────────────────────────────────────────
-- 0. Ensure Core Tables & Columns Exist Before Applying Constraints
-- ─────────────────────────────────────────────────────────────────────────────
-- Ensure profiles table and ai_insights_enabled column exist
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT,
    display_name TEXT,
    avatar_url TEXT,
    currency_code TEXT NOT NULL DEFAULT 'INR',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public.profiles 
    ADD COLUMN IF NOT EXISTS ai_insights_enabled BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles' AND policyname = 'Users can view own profile'
    ) THEN
        CREATE POLICY "Users can view own profile" ON public.profiles FOR SELECT USING (auth.uid() = id);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles' AND policyname = 'Users can update own profile'
    ) THEN
        CREATE POLICY "Users can update own profile" ON public.profiles FOR UPDATE USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'profiles' AND policyname = 'Users can insert own profile'
    ) THEN
        CREATE POLICY "Users can insert own profile" ON public.profiles FOR INSERT WITH CHECK (auth.uid() = id);
    END IF;
END $$;

-- Ensure app_config table and gemini_model column exist
CREATE TABLE IF NOT EXISTS public.app_config (
    id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
    monetization_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    grandfather_cutoff TIMESTAMP WITH TIME ZONE
);

ALTER TABLE public.app_config 
    ADD COLUMN IF NOT EXISTS gemini_model TEXT NOT NULL DEFAULT 'gemini-2.5-flash';

INSERT INTO public.app_config (id, monetization_enabled, gemini_model)
VALUES (TRUE, FALSE, 'gemini-2.5-flash')
ON CONFLICT (id) DO UPDATE 
SET gemini_model = COALESCE(public.app_config.gemini_model, 'gemini-2.5-flash');

ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'app_config' AND policyname = 'Anyone can read app_config'
    ) THEN
        CREATE POLICY "Anyone can read app_config" ON public.app_config FOR SELECT USING (TRUE);
    END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. Precision Currency: Standardize amount to NUMERIC(14,2)
-- ─────────────────────────────────────────────────────────────────────────────
DO $$ 
BEGIN
    -- expenses.amount
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'expenses' AND column_name = 'amount'
    ) THEN
        ALTER TABLE public.expenses 
            ALTER COLUMN amount TYPE NUMERIC(14,2) USING ROUND(amount::numeric, 2);
    END IF;

    -- subscriptions.amount
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'subscriptions' AND column_name = 'amount'
    ) THEN
        ALTER TABLE public.subscriptions 
            ALTER COLUMN amount TYPE NUMERIC(14,2) USING ROUND(amount::numeric, 2);
    END IF;

    -- budgets.amount
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'budgets' AND column_name = 'amount'
    ) THEN
        ALTER TABLE public.budgets 
            ALTER COLUMN amount TYPE NUMERIC(14,2) USING ROUND(amount::numeric, 2);
    END IF;

    -- ledger_entries.amount
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'ledger_entries' AND column_name = 'amount'
    ) THEN
        ALTER TABLE public.ledger_entries 
            ALTER COLUMN amount TYPE NUMERIC(14,2) USING ROUND(amount::numeric, 2);
    END IF;

    -- recurring_expenses.amount
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'recurring_expenses' AND column_name = 'amount'
    ) THEN
        ALTER TABLE public.recurring_expenses 
            ALTER COLUMN amount TYPE NUMERIC(14,2) USING ROUND(amount::numeric, 2);
    END IF;
END $$;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. Cross-Tenant Integrity: Ledger People & Ledger Entries
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.ledger_people (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
    UNIQUE (user_id, name)
);

CREATE TABLE IF NOT EXISTS public.ledger_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    person_id UUID NOT NULL REFERENCES public.ledger_people(id) ON DELETE CASCADE,
    direction TEXT NOT NULL CHECK (direction IN ('gave', 'received')),
    amount NUMERIC(14,2) NOT NULL CHECK (amount > 0),
    entry_date DATE NOT NULL,
    note TEXT,
    is_settled BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Ensure unique (user_id, id) exists on ledger_people for composite FK
ALTER TABLE public.ledger_people DROP CONSTRAINT IF EXISTS ledger_people_user_id_id_key;
ALTER TABLE public.ledger_people ADD CONSTRAINT ledger_people_user_id_id_key UNIQUE (user_id, id);

-- Replace simple person_id FK with composite (user_id, person_id) FK
ALTER TABLE public.ledger_entries DROP CONSTRAINT IF EXISTS ledger_entries_person_id_fkey;
ALTER TABLE public.ledger_entries DROP CONSTRAINT IF EXISTS ledger_entries_user_id_person_id_fkey;
ALTER TABLE public.ledger_entries
    ADD CONSTRAINT ledger_entries_user_id_person_id_fkey
    FOREIGN KEY (user_id, person_id)
    REFERENCES public.ledger_people (user_id, id)
    ON DELETE CASCADE;

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. Cross-Tenant Integrity: Tags & Expense Tags
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.tags (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    color TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
    UNIQUE (user_id, name)
);

CREATE TABLE IF NOT EXISTS public.expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    category_id TEXT NOT NULL DEFAULT 'other',
    amount NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    expense_date DATE NOT NULL,
    note TEXT,
    import_job_id UUID,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

CREATE TABLE IF NOT EXISTS public.expense_tags (
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    expense_id UUID NOT NULL REFERENCES public.expenses(id) ON DELETE CASCADE,
    tag_id UUID NOT NULL REFERENCES public.tags(id) ON DELETE CASCADE,
    PRIMARY KEY (expense_id, tag_id)
);

-- Ensure unique (user_id, id) on tags and expenses
ALTER TABLE public.tags DROP CONSTRAINT IF EXISTS tags_user_id_id_key;
ALTER TABLE public.tags ADD CONSTRAINT tags_user_id_id_key UNIQUE (user_id, id);

ALTER TABLE public.expenses DROP CONSTRAINT IF EXISTS expenses_user_id_id_key;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_user_id_id_key UNIQUE (user_id, id);

-- Ensure user_id column exists on expense_tags
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_schema = 'public' AND table_name = 'expense_tags' AND column_name = 'user_id'
    ) THEN
        ALTER TABLE public.expense_tags ADD COLUMN user_id UUID;
        
        -- Backfill user_id from parent expense
        UPDATE public.expense_tags et
        SET user_id = e.user_id
        FROM public.expenses e
        WHERE et.expense_id = e.id AND et.user_id IS NULL;
        
        ALTER TABLE public.expense_tags ALTER COLUMN user_id SET NOT NULL;
    END IF;
END $$;

-- Enforce foreign keys on expense_tags
ALTER TABLE public.expense_tags DROP CONSTRAINT IF EXISTS expense_tags_expense_id_fkey;
ALTER TABLE public.expense_tags DROP CONSTRAINT IF EXISTS expense_tags_tag_id_fkey;
ALTER TABLE public.expense_tags DROP CONSTRAINT IF EXISTS expense_tags_user_expense_fkey;
ALTER TABLE public.expense_tags DROP CONSTRAINT IF EXISTS expense_tags_user_tag_fkey;

-- Standard single-column foreign keys required by PostgREST for relationship embedding (select '*, tags(*)')
ALTER TABLE public.expense_tags
    ADD CONSTRAINT expense_tags_expense_id_fkey
    FOREIGN KEY (expense_id)
    REFERENCES public.expenses (id)
    ON DELETE CASCADE;

ALTER TABLE public.expense_tags
    ADD CONSTRAINT expense_tags_tag_id_fkey
    FOREIGN KEY (tag_id)
    REFERENCES public.tags (id)
    ON DELETE CASCADE;

-- Composite foreign keys enforcing cross-tenant match at the database engine level
ALTER TABLE public.expense_tags
    ADD CONSTRAINT expense_tags_user_expense_fkey
    FOREIGN KEY (user_id, expense_id)
    REFERENCES public.expenses (user_id, id)
    ON DELETE CASCADE;

ALTER TABLE public.expense_tags
    ADD CONSTRAINT expense_tags_user_tag_fkey
    FOREIGN KEY (user_id, tag_id)
    REFERENCES public.tags (user_id, id)
    ON DELETE CASCADE;

-- Update RLS policies on expense_tags to check both expense and tag tenant ownership
ALTER TABLE public.expense_tags ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own expense tags" ON public.expense_tags;
DROP POLICY IF EXISTS "Users can view own expense tags" ON public.expense_tags;
CREATE POLICY "Users can view own expense tags"
    ON public.expense_tags FOR SELECT
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert their own expense tags" ON public.expense_tags;
DROP POLICY IF EXISTS "Users can insert own expense tags" ON public.expense_tags;
CREATE POLICY "Users can insert own expense tags"
    ON public.expense_tags FOR INSERT
    WITH CHECK (
        auth.uid() = user_id
        AND EXISTS (SELECT 1 FROM public.expenses e WHERE e.id = expense_tags.expense_id AND e.user_id = auth.uid())
        AND EXISTS (SELECT 1 FROM public.tags t WHERE t.id = expense_tags.tag_id AND t.user_id = auth.uid())
    );

DROP POLICY IF EXISTS "Users can delete their own expense tags" ON public.expense_tags;
DROP POLICY IF EXISTS "Users can delete own expense tags" ON public.expense_tags;
CREATE POLICY "Users can delete own expense tags"
    ON public.expense_tags FOR DELETE
    USING (auth.uid() = user_id);

-- Auto-assign user_id on expense_tags if omitted by legacy client
CREATE OR REPLACE FUNCTION public.set_expense_tag_user_id()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.user_id IS NULL THEN
        SELECT user_id INTO NEW.user_id FROM public.expenses WHERE id = NEW.expense_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trigger_set_expense_tag_user_id ON public.expense_tags;
CREATE TRIGGER trigger_set_expense_tag_user_id
    BEFORE INSERT ON public.expense_tags
    FOR EACH ROW EXECUTE FUNCTION public.set_expense_tag_user_id();

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. Budget Duplicate Prevention: NULLS NOT DISTINCT
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.budgets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    year INT NOT NULL,
    month INT NOT NULL CHECK (month BETWEEN 1 AND 12),
    category_id TEXT,
    amount NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Deduplicate any existing duplicate budgets before adding unique constraint
DELETE FROM public.budgets b1
USING public.budgets b2
WHERE b1.id > b2.id
  AND b1.user_id = b2.user_id
  AND b1.year = b2.year
  AND b1.month = b2.month
  AND (b1.category_id = b2.category_id OR (b1.category_id IS NULL AND b2.category_id IS NULL));

ALTER TABLE public.budgets DROP CONSTRAINT IF EXISTS budgets_user_id_category_id_month_year_key;
ALTER TABLE public.budgets DROP CONSTRAINT IF EXISTS budgets_user_id_year_month_category_id_key;
DROP INDEX IF EXISTS unique_user_budget_scope;

CREATE UNIQUE INDEX unique_user_budget_scope
    ON public.budgets (user_id, year, month, category_id) NULLS NOT DISTINCT;

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. Category Cleanup Trigger: Prevent Orphaned Expenses/Budgets
-- ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.categories (
    id TEXT PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    icon TEXT,
    color TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

CREATE TABLE IF NOT EXISTS public.subscriptions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    amount NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    category_id TEXT NOT NULL DEFAULT 'other',
    billing_cycle TEXT NOT NULL CHECK (billing_cycle IN ('weekly', 'monthly', 'yearly')),
    next_renewal_date DATE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

CREATE TABLE IF NOT EXISTS public.recurring_expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    amount NUMERIC(14,2) NOT NULL CHECK (amount >= 0),
    category_id TEXT NOT NULL DEFAULT 'other',
    frequency TEXT NOT NULL DEFAULT 'monthly',
    start_date DATE NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

CREATE OR REPLACE FUNCTION public.handle_deleted_category()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE public.expenses 
    SET category_id = 'other' 
    WHERE category_id = OLD.id AND user_id = OLD.user_id;

    UPDATE public.subscriptions 
    SET category_id = 'other' 
    WHERE category_id = OLD.id AND user_id = OLD.user_id;

    UPDATE public.recurring_expenses 
    SET category_id = 'other' 
    WHERE category_id = OLD.id AND user_id = OLD.user_id;

    DELETE FROM public.budgets 
    WHERE category_id = OLD.id AND user_id = OLD.user_id;

    RETURN OLD;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DROP TRIGGER IF EXISTS trigger_handle_deleted_category ON public.categories;
CREATE TRIGGER trigger_handle_deleted_category
    BEFORE DELETE ON public.categories
    FOR EACH ROW EXECUTE FUNCTION public.handle_deleted_category();

-- Notify PostgREST to immediately refresh its schema cache
NOTIFY pgrst, 'reload schema';

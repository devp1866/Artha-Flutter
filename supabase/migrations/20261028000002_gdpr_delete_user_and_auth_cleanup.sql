-- Artha Migration: GDPR-Compliant Data Wipe RPC
-- Version: 20261028000002

-- ─────────────────────────────────────────────────────────────────────────────
-- delete_user() RPC
-- Wipes all user-associated data across all user tables in exact reverse FK order,
-- and permanently deletes the auth.users record.
-- ─────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.delete_user()
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
    _uid UUID;
BEGIN
    _uid := auth.uid();
    IF _uid IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    -- 1. Insights & Analytics Caches
    IF to_regclass('public.insights_cache') IS NOT NULL THEN
        DELETE FROM public.insights_cache WHERE user_id = _uid;
    END IF;

    -- 2. Ledger Reminders & Entries before People (FK dependency)
    IF to_regclass('public.ledger_reminders') IS NOT NULL THEN
        DELETE FROM public.ledger_reminders WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.ledger_entries') IS NOT NULL THEN
        DELETE FROM public.ledger_entries WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.ledger_people') IS NOT NULL THEN
        DELETE FROM public.ledger_people WHERE user_id = _uid;
    END IF;

    -- 3. Expense Tags before Expenses and Tags
    IF to_regclass('public.expense_tags') IS NOT NULL THEN
        DELETE FROM public.expense_tags WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.expenses') IS NOT NULL THEN
        DELETE FROM public.expenses WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.tags') IS NOT NULL THEN
        DELETE FROM public.tags WHERE user_id = _uid;
    END IF;

    -- 4. Recurring, Subscriptions, Budgets, and Imports
    IF to_regclass('public.recurring_expenses') IS NOT NULL THEN
        DELETE FROM public.recurring_expenses WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.subscriptions') IS NOT NULL THEN
        DELETE FROM public.subscriptions WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.budgets') IS NOT NULL THEN
        DELETE FROM public.budgets WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.import_jobs') IS NOT NULL THEN
        DELETE FROM public.import_jobs WHERE user_id = _uid;
    END IF;

    -- 5. Custom Categories
    IF to_regclass('public.categories') IS NOT NULL THEN
        DELETE FROM public.categories WHERE user_id = _uid;
    END IF;

    -- 6. Entitlements & Profile
    IF to_regclass('public.user_entitlements') IS NOT NULL THEN
        DELETE FROM public.user_entitlements WHERE user_id = _uid;
    END IF;

    IF to_regclass('public.profiles') IS NOT NULL THEN
        DELETE FROM public.profiles WHERE id = _uid;
    END IF;

    -- 7. Permanently delete the auth identity from auth.users
    DELETE FROM auth.users WHERE id = _uid;

    RETURN json_build_object(
        'success', TRUE,
        'deleted_user_id', _uid::text,
        'message', 'User and all associated personal data permanently removed'
    );
END;
$$;

-- Restrict execution to authenticated users only
REVOKE ALL ON FUNCTION public.delete_user() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_user() TO authenticated;

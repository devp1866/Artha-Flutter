-- =============================================================================
-- FIX: User Account Deletion — HTTP 500 on admin.deleteUser
-- =============================================================================
-- ROOT CAUSE:
--   user_entitlements, ledger_people, ledger_entries, and import_jobs
--   all have FOREIGN KEY references to auth.users WITHOUT "ON Delete CASCADE".
--   When the Edge Function calls auth.admin.deleteUser(), Postgres raises a
--   FK constraint violation → Supabase Auth API returns HTTP 500.
--
-- SOLUTION (run this entire file in Supabase SQL Editor → Run):
--   1. Re-add all user_id FKs with ON DELETE CASCADE
--   2. Create delete_user() RPC for a robust Flutter-callable data-wipe
-- =============================================================================

-- ─────────────────────────────────────────────────────────────────────────────
-- 1. user_entitlements — PRIMARY CAUSE (no cascade on auth.users reference)
-- ─────────────────────────────────────────────────────────────────────────────
ALTER TABLE public.user_entitlements
  DROP CONSTRAINT IF EXISTS user_entitlements_user_id_fkey;

ALTER TABLE public.user_entitlements
  ADD CONSTRAINT user_entitlements_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES auth.users(id)
  ON DELETE CASCADE;

-- ─────────────────────────────────────────────────────────────────────────────
-- 2. ledger_people
-- ─────────────────────────────────────────────────────────────────────────────
ALTER TABLE public.ledger_people
  DROP CONSTRAINT IF EXISTS ledger_people_user_id_fkey;

ALTER TABLE public.ledger_people
  ADD CONSTRAINT ledger_people_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES auth.users(id)
  ON DELETE CASCADE;

-- ─────────────────────────────────────────────────────────────────────────────
-- 3. ledger_entries
-- ─────────────────────────────────────────────────────────────────────────────
ALTER TABLE public.ledger_entries
  DROP CONSTRAINT IF EXISTS ledger_entries_user_id_fkey;

ALTER TABLE public.ledger_entries
  ADD CONSTRAINT ledger_entries_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES auth.users(id)
  ON DELETE CASCADE;

-- ─────────────────────────────────────────────────────────────────────────────
-- 4. import_jobs
-- ─────────────────────────────────────────────────────────────────────────────
ALTER TABLE public.import_jobs
  DROP CONSTRAINT IF EXISTS import_jobs_user_id_fkey;

ALTER TABLE public.import_jobs
  ADD CONSTRAINT import_jobs_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES auth.users(id)
  ON DELETE CASCADE;

-- ─────────────────────────────────────────────────────────────────────────────
-- 5. delete_user() RPC
--    Called by Flutter app after data cleanup, before Edge Function fires.
--    SECURITY DEFINER gives it service-level access to delete rows even
--    where RLS would normally block. delete_rule on all FKs ensures Postgres
--    never sees a dangling reference when we later delete from auth.users.
-- ─────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.delete_user()
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  _uid uuid;
BEGIN
  _uid := auth.uid();
  IF _uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Child/junction tables first to avoid FK violations
  DELETE FROM public.expense_tags
    WHERE expense_id IN (
      SELECT id FROM public.expenses WHERE user_id = _uid
    );

  -- Top-level data tables
  DELETE FROM public.expenses       WHERE user_id = _uid;
  DELETE FROM public.categories     WHERE user_id = _uid;
  DELETE FROM public.budgets        WHERE user_id = _uid;
  DELETE FROM public.subscriptions  WHERE user_id = _uid;
  DELETE FROM public.tags           WHERE user_id = _uid;
  DELETE FROM public.import_jobs    WHERE user_id = _uid;

  -- Ledger: entries BEFORE people (ledger_entries.person_id -> ledger_people)
  DELETE FROM public.ledger_entries WHERE user_id = _uid;
  DELETE FROM public.ledger_people  WHERE user_id = _uid;

  -- Entitlements last (direct FK to auth.users)
  DELETE FROM public.user_entitlements WHERE user_id = _uid;

  RETURN json_build_object('success', true, 'user_id', _uid::text);
END;
$$;

-- Restrict: only authenticated users can call their own deletion
REVOKE ALL ON FUNCTION public.delete_user() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_user() TO authenticated;

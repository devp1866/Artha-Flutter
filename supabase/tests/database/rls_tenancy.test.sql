-- pgTAP Test Suite: RLS & Cross-Tenant Isolation Tests
-- Run with: pg_prove -U postgres -d postgres supabase/tests/database/rls_tenancy.test.sql

BEGIN;
SELECT plan(21);

-- Enable pgtap extension if not already enabled
CREATE EXTENSION IF NOT EXISTS pgtap;

-- ─────────────────────────────────────────────────────────────────────────────
-- Test Setup: Create Two Isolated Test Tenants
-- ─────────────────────────────────────────────────────────────────────────────
\set tenant_a 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
\set tenant_b 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'

INSERT INTO auth.users (id, email)
VALUES 
    (:'tenant_a', 'tenant_a@artha.test'),
    (:'tenant_b', 'tenant_b@artha.test')
ON CONFLICT (id) DO NOTHING;

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 1: RLS Enabled on All Core Tables
-- ─────────────────────────────────────────────────────────────────────────────
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'expenses'),
    true,
    'RLS should be enabled on expenses'
);
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'tags'),
    true,
    'RLS should be enabled on tags'
);
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'expense_tags'),
    true,
    'RLS should be enabled on expense_tags'
);
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'ledger_entries'),
    true,
    'RLS should be enabled on ledger_entries'
);
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'budgets'),
    true,
    'RLS should be enabled on budgets'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 2: Cross-Tenant Tag Linking Prevention (Composite Foreign Key & RLS)
-- ─────────────────────────────────────────────────────────────────────────────
-- Setup: Tenant B creates an expense and a tag
INSERT INTO public.expenses (id, user_id, amount, expense_date)
VALUES ('11111111-1111-1111-1111-111111111111', :'tenant_b', 500.00, '2026-10-01')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tags (id, user_id, name)
VALUES ('22222222-2222-2222-2222-222222222222', :'tenant_b', 'Tenant B Secret')
ON CONFLICT (id) DO NOTHING;

-- Setup: Tenant A creates an expense and tag
INSERT INTO public.expenses (id, user_id, amount, expense_date)
VALUES ('33333333-3333-3333-3333-333333333333', :'tenant_a', 250.00, '2026-10-01')
ON CONFLICT (id) DO NOTHING;

-- Test: Tenant A attempts to link Tenant B's tag to Tenant A's expense
SELECT throws_ok(
    $$
        INSERT INTO public.expense_tags (user_id, expense_id, tag_id)
        VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222222')
    $$,
    '23503', -- foreign_key_violation
    NULL,
    'Tenant A cannot attach Tenant B tag to their expense (Foreign Key Violation)'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 3: Cross-Tenant Ledger Entry Linking Prevention
-- ─────────────────────────────────────────────────────────────────────────────
-- Setup: Tenant B creates a ledger person
INSERT INTO public.ledger_people (id, user_id, name)
VALUES ('44444444-4444-4444-4444-444444444444', :'tenant_b', 'Tenant B Contact')
ON CONFLICT (id) DO NOTHING;

-- Test: Tenant A attempts to create an entry pointing at Tenant B's contact
SELECT throws_ok(
    $$
        INSERT INTO public.ledger_entries (user_id, person_id, direction, amount, entry_date)
        VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'gave', 1000.00, '2026-10-01')
    $$,
    '23503', -- foreign_key_violation
    NULL,
    'Tenant A cannot create a ledger entry pointing at Tenant B person'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 4: Budget Duplicate Prevention (NULLS NOT DISTINCT)
-- ─────────────────────────────────────────────────────────────────────────────
-- Insert first overall budget
INSERT INTO public.budgets (user_id, year, month, category_id, amount)
VALUES (:'tenant_a', 2026, 10, NULL, 50000.00);

-- Second overall budget for the same month must fail unique constraint
SELECT throws_ok(
    $$
        INSERT INTO public.budgets (user_id, year, month, category_id, amount)
        VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 2026, 10, NULL, 60000.00)
    $$,
    '23505', -- unique_violation
    NULL,
    'Duplicate overall budget for the same month must fail unique constraint'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 5: High Precision Money Storage (No floating point drift)
-- ─────────────────────────────────────────────────────────────────────────────
INSERT INTO public.expenses (user_id, amount, expense_date)
VALUES (:'tenant_a', 19.99, '2026-10-01');

SELECT results_eq(
    $$
        SELECT amount FROM public.expenses WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' AND amount = 19.99
    $$,
    $$ VALUES (19.99::numeric(14,2)) $$,
    'Expenses amount stored as exact NUMERIC(14,2)'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 6: App Config Dynamic Gemini Model Exists
-- ─────────────────────────────────────────────────────────────────────────────
SELECT results_eq(
    $$ SELECT gemini_model FROM public.app_config WHERE id = TRUE $$,
    $$ VALUES ('gemini-4-hydrogen'::text) $$,
    'app_config gemini_model is gemini-4-hydrogen'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 7: Cross-user read & write blocked by RLS (authenticated as Tenant A)
-- ─────────────────────────────────────────────────────────────────────────────
SET LOCAL ROLE authenticated;
SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'role', 'authenticated', 'aal', 'aal1')::text,
    true
);

SELECT is(
    (SELECT count(*)::int FROM public.expenses WHERE user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
    0,
    'Tenant A cannot read Tenant B expenses'
);

SELECT throws_ok(
    $$
        INSERT INTO public.expenses (user_id, category_id, amount, expense_date)
        VALUES ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'food', 100.00, '2026-10-02')
    $$,
    '42501',
    NULL,
    'Tenant A cannot insert expense owned by Tenant B'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 8: MFA user blocked at aal1 and allowed at aal2
-- ─────────────────────────────────────────────────────────────────────────────
RESET ROLE;
INSERT INTO auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at)
VALUES (
    '99999999-9999-9999-9999-999999999999',
    :'tenant_a',
    'Test TOTP',
    'totp',
    'verified',
    now(),
    now()
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'role', 'authenticated', 'aal', 'aal1')::text,
    true
);

SELECT is(
    (SELECT count(*)::int FROM public.expenses WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
    0,
    'MFA-enrolled Tenant A cannot read expenses at aal1'
);

SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'role', 'authenticated', 'aal', 'aal2')::text,
    true
);

SELECT ok(
    (SELECT count(*)::int FROM public.expenses WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') > 0,
    'MFA-enrolled Tenant A can read own expenses at aal2'
);

-- ─────────────────────────────────────────────────────────────────────────────
-- Test 9: Phase 5A & 5B accounts/incomes RLS, composite FK & aal2
-- ─────────────────────────────────────────────────────────────────────────────
RESET ROLE;
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'accounts'),
    true,
    'RLS should be enabled on accounts'
);
SELECT is(
    (SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'incomes'),
    true,
    'RLS should be enabled on incomes'
);

INSERT INTO public.accounts (id, user_id, name, type)
VALUES
    ('11111111-1111-1111-1111-111111111111', :'tenant_a', 'Tenant A UPI', 'upi'),
    ('22222222-2222-2222-2222-222222222222', :'tenant_b', 'Tenant B Bank', 'bank');

INSERT INTO public.incomes (id, user_id, amount, source, account_id, income_date)
VALUES
    ('33333333-3333-3333-3333-333333333333', :'tenant_a', 50000.00, 'Salary', '11111111-1111-1111-1111-111111111111', '2026-12-01'),
    ('44444444-4444-4444-4444-444444444444', :'tenant_b', 60000.00, 'Salary', '22222222-2222-2222-2222-222222222222', '2026-12-01');

SELECT throws_ok(
    $$
        INSERT INTO public.expenses (user_id, category_id, amount, expense_date, account_id)
        VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'food', 250.00, '2026-12-02', '22222222-2222-2222-2222-222222222222')
    $$,
    '23503', -- foreign_key_violation via composite (user_id, account_id)
    NULL,
    'Expense cannot reference another user''s account_id'
);

SET LOCAL ROLE authenticated;
SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'role', 'authenticated', 'aal', 'aal1')::text,
    true
);

SELECT is(
    (SELECT count(*)::int FROM public.accounts WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
    0,
    'MFA-enrolled Tenant A cannot read accounts at aal1'
);

SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'role', 'authenticated', 'aal', 'aal2')::text,
    true
);

SELECT is(
    (SELECT count(*)::int FROM public.accounts WHERE user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
    0,
    'Tenant A cannot read Tenant B accounts'
);

SELECT is(
    (SELECT count(*)::int FROM public.incomes WHERE user_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'),
    0,
    'Tenant A cannot read Tenant B incomes'
);

SELECT ok(
    (SELECT count(*)::int FROM public.incomes WHERE user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa') > 0,
    'MFA-enrolled Tenant A can read own incomes at aal2'
);

RESET ROLE;

SELECT * FROM finish();
ROLLBACK;


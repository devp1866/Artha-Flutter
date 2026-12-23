# Artha upgrade plan

## Goal
Take Artha from a strong prototype to a production-ready, showcase-quality app: no silent data loss, enforced security, store readiness, clean architecture, and four new features (income, accounts, Share to Artha, demo mode).

Read `AGENTS.md` first. Do one phase at a time, in order. The issues below were found by reading the code, so confirm each before changing it.

---

## Phase 0: Safety net and schema truth

No behaviour changes in this phase.

1. Run `flutter analyze` and `flutter test`. Record the baseline.
2. Remove `pubspec.lock` from `.gitignore` and commit it. Pin one exact Flutter version locally and in all workflows.
3. Run `supabase init` if `supabase/config.toml` is missing. Get `supabase start` and `supabase db reset` (local only) working from an empty database.
4. **Fix schema drift.** Compare every Dart model and every Supabase query with (a) the migrations and (b) the schema dump I give you. Produce a table of differences. Known ones:
   - The app reads, writes and sorts by `recurring_expenses.next_date`, but the migrations define `start_date` and no `next_date`.
   - The app's `ImportJob` uses `row_count`, but the migrations define `total_rows`, `imported_rows` and `failed_rows`.
5. Fix drift with a new additive migration that is safe on both an empty database and my existing one. Backfill where needed. A new row from the current app must not fail because of an old `NOT NULL` column.
6. Move any SQL still needed from `helpers/` and `supabase/helpers/` into migrations. List the rest for me to delete.
7. The baseline migration uses plain `CREATE POLICY`, so pushing it to a database that already has those policies will fail. After comparing schemas, tell me exactly which versions to mark with `supabase migration repair --status applied <version>`. Only mark a migration applied if its effects are really present.

**Done when:** a fresh local database supports every screen, including recurring bills and file import, and `supabase test db` passes.

---

## Phase 1: Money in integer paise

1. Create one `Money` value type backed by `int` minor units (scale 100 for all currencies). Replace or absorb `CurrencyDecimal`.
2. Replace `double` money in all models, providers, calculations, parsers, charts, exports and widgets. Percentages and ratios may stay `double`.
3. Keep Postgres `NUMERIC(14,2)`.
4. Upgrade the SQLite schema version with an `onUpgrade` migration from `REAL` to `INTEGER` using `ROUND(amount * 100)`. No existing local data or queued change may be lost.
5. Old queued payloads and old backup files with decimal amounts must still load.
6. Splits must add up exactly to the total. Distribute leftover paise deterministically and remove the 0.05 tolerance.

**Tests:** 0.1 + 0.2, 100 split three ways, large values, negative balances, SQLite upgrade from the old version, old backup restore.

---

## Phase 2: Data correctness and sync

1. **1,000-row truncation.** `fetchAll` and other unbounded queries have no pagination, so history, CSV export and backup can silently miss rows. Page with `.range()` using a stable order (date, then id) until a short page arrives. Check every unbounded query, including ledger data. Test with 2,500 rows.
2. **Tags lost offline.** `_syncUpdateExpense` does not sync tags. Save an expense and its tags atomically, ideally with a `security invoker` database function that is safe to retry.
3. **Deleted expenses return.** `delete()` leaves a pending insert in the queue. Make delete cancel or supersede pending changes for that record.
4. Sync when the network returns, not only on start and resume. Prevent two syncs running at once.
5. Expired sessions must refresh and retry, not move changes to the failed list. A failure to write the queue must be shown to the user, never swallowed.
6. **Save locally first.** Adding, editing and deleting must update the UI immediately and sync in the background.
7. **Two devices.** Add `updated_at` (set by a trigger) to editable tables. Never let an older queued edit silently overwrite a newer server row. Propose the conflict rule, including delete versus edit, before implementing.
8. **Account deletion.** `deleteAccount` swallows errors and then wipes local data. Make one server-side path in the `delete-account` Edge Function that requires a recent login, removes storage files and the auth user (rows cascade), and returns success only when done. Remove the client's table-by-table fallback. On failure, keep local data and show an error. Keep the released app working during the changeover.

**Tests:** each bug above, plus offline add, edit, delete and reconnect in different orders.

---

## Phase 3: Security

1. **Enforce 2FA in the database.** Add a restrictive policy to every user-owned table so users with a verified factor need `aal2`. Users without MFA keep working. Follow the Supabase MFA guide:

```sql
create policy "require_aal2_if_enrolled"
on public.expenses
as restrictive
to authenticated
using (
  array[(select auth.jwt()->>'aal')] <@ (
    select case when count(id) > 0 then array['aal2']
                else array['aal1','aal2'] end
    from auth.mfa_factors
    where (select auth.uid()) = user_id and status = 'verified'
  )
);
```

2. `SECURITY DEFINER` functions such as `delete_user()` and Edge Functions using the service role bypass RLS. Check the assurance level inside each one, or remove it.
3. Add pgTAP tests: cross-user read and write fails; MFA user at `aal1` is blocked; `aal2` succeeds.
4. Encrypt the local database (SQLCipher) with a random key in secure storage, and migrate existing data safely. Store the Supabase session in secure storage without logging users out if possible.
5. Set `android:allowBackup="false"` and add data extraction rules.
6. Explicit sign-out warns about unsynced changes, then clears local data and widgets. Auto-lock must lock the app, not sign out or wipe. Add a real inactivity timer for the foreground.
7. Replace the custom backup cipher with AES-256-GCM from a maintained library. Use PBKDF2-HMAC-SHA256 with at least 600,000 iterations, off the UI thread. New format is versioned; old backups still restore.
8. AI function: per-user daily limit enforced atomically in the database, input size limits, generic error messages, pinned dependencies, the user's own currency instead of a fixed ₹, and no automatic opt-in from a request flag.
9. Remove the hardcoded Supabase URL, anon key and Sentry DSN from workflows. Fail the build if a secret is missing. Separate dev, staging and production configs.

---

## Phase 4: Architecture and quality

Do this before the new features, because demo mode depends on it.

1. Put repository interfaces between the UI/providers and Supabase/SQLite.
2. Review every `catch (_)`. Add consistent error types, user-facing messages and Sentry reporting with sensitive data scrubbed.
3. Split very large screens and services into smaller files, with no behaviour change. One file per commit, tests passing each time.
4. Replace the placeholder `widget_test.dart`. Add widget tests for key screens and an integration test: sign in, add an expense offline, reconnect, verify it synced.
5. `test/rls_test.dart` must not pass when it could not connect. Skip it visibly or replace it with pgTAP.
6. CI must run analyze, all tests and `supabase test db`.

---

## Phase 5: New features

**Every new table or field must also be covered by:** RLS and the `aal2` policy, indexes, `updated_at`, account deletion, local database, offline queue, backup and restore (old backups still work), CSV/PDF export, tests and demo data.

### 5A. Accounts and payment methods
- Table `accounts`: `id`, `user_id`, `name`, `type` (cash, upi, bank, card, wallet), `is_archived`, timestamps. Unique `(user_id, id)`.
- Nullable `account_id` on `expenses`, with a composite foreign key on `(user_id, account_id)` so users cannot reference each other's accounts.
- Defaults: Cash, UPI, Bank. Archive instead of delete. Remember the last one used.
- Show spending by account and filter history by it.
- Out of scope: balances, transfers, bank linking.

### 5B. Income and cash flow
- Table `incomes`: `id`, `user_id`, `amount numeric(14,2) > 0`, `source`, `account_id`, `income_date`, `note`, timestamps.
- Add, edit, delete and history, working offline. A one-tap "repeat last salary".
- Home: income, spent, balance and savings rate for the month.
- "Safe to spend today" = max(0, limit − spent − unpaid bills due this month) ÷ days left including today. The limit is the overall budget if set, otherwise the month's income. With neither, show a prompt instead of a number.
- Do not count a bill twice if it is already recorded as an expense.
- Money a friend pays back is not income.

### 5C. Share to Artha (Android first)
- Accept shared text and images through Android share intents.
- Text goes to the existing transaction parser, images to the existing OCR. Add parsing for UPI success screenshots.
- Always show a pre-filled review screen. Never auto-save. Debits become expenses, credits become income.
- Reject OTP and promotional messages. Warn about likely duplicates.
- If the app is locked or signed out, hold the item until unlock or login.
- Process on the device and delete temporary files afterwards.
- Do not request SMS permissions. iOS share extension is a later task.
- Test with made-up or redacted samples from several banks and UPI apps.

### 5D. Demo mode
- "Try with sample data" on the login screen.
- Uses a separate local database with three months of realistic fake data.
- No Supabase calls, sync, AI, notifications or home-widget updates.
- A visible "Demo" banner and an exit button that wipes demo data. Demo data never mixes with a real account.

### 5E. Experience
- Quick add in three steps: amount, suggested category (from merchant history), save. Other fields stay optional.
- A simpler default Home for new users; advanced cards can be switched on.
- English, Hindi and Gujarati using Flutter `gen-l10n`. Mark translations that need human review.
- Screen-reader labels, large text without overflow, good contrast in both themes.
- Clear loading, empty, error and offline states.

---

## Phase 6: Release and showcase

1. Remove `USE_EXACT_ALARM` and `SCHEDULE_EXACT_ALARM`; use inexact scheduling.
2. Ask me to confirm the application ID before the first store upload.
3. Check current Google Play requirements (target SDK, Data safety, account deletion) against official pages.
4. Provide the text for a web account-deletion page, and a Data safety and privacy checklist covering the AI feature, Sentry, export and consent.
5. README: accurate claims only, correct version and workflow list, architecture diagram, setup from a clean clone, screenshots placeholders, demo instructions, known limitations. Remove "Enterprise-Grade" and "zero-trust".
6. Delete the outdated `PUBLISH_TODO.md`. Ask me which `LICENSE` to add.
7. iOS signing and TestFlight only if I confirm I have an Apple Developer account.

---

## Phase report format
At the end of each phase, give me:
1. What changed, by file.
2. Test and analyze output.
3. Supabase steps I must run, with exact commands, in order, and how to roll back.
4. What I should test by hand on a phone.
5. Anything skipped, uncertain or not verified.

---

## Supabase: steps I (the owner) do myself

I use my live database. There is no staging project and no Docker or CLI. See the safety rules in `AGENTS.md`; they override steps elsewhere in this plan that need those tools. Database tests that cannot run are reported as not verified.

**Before Phase 0, and again before every SQL script**

1. In the SQL Editor, count the rows:
```sql
select 'expenses' as t, count(*) from expenses
union all select 'categories', count(*) from categories
union all select 'tags', count(*) from tags
union all select 'expense_tags', count(*) from expense_tags
union all select 'budgets', count(*) from budgets
union all select 'subscriptions', count(*) from subscriptions
union all select 'recurring_expenses', count(*) from recurring_expenses
union all select 'ledger_people', count(*) from ledger_people
union all select 'ledger_entries', count(*) from ledger_entries;
```
2. In the Table Editor, export each of those tables as CSV. Check that each file has as many rows as the count. Keep the files outside the project folder and never give them to the agent.

**Once, for Phase 0: describe the database**

Run each query, download the result as CSV and put it in the project folder. Delete these files after Phase 0.
```sql
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
order by table_name, ordinal_position;
```
```sql
select tablename, policyname, permissive, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public';
```
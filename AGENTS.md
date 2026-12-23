# Artha: rules for the coding agent

Artha is a Flutter expense and money tracker (Riverpod, go_router, SQLite cache, Supabase with Postgres, RLS and Edge Functions). It handles real financial data. Correctness and privacy come before features and speed.

The full work plan is in `ANTIGRAVITY_PLAN.md`.

## How to work
- Do ONE phase at a time. Show a plan first and wait for my approval before editing.
- At the end of a phase, stop, report, and wait. Never start the next phase on your own.
- Work on a branch per phase. Make small commits with clear messages.
- The plan's findings came from reading the code, not running it. Confirm each one in the current code before fixing it. If one is wrong, say so and skip it.
- For every bug: write a failing test, fix it, show the test passing.
- Run `flutter analyze` and `flutter test` before saying anything is done. Paste the real results. If you could not run something, say that plainly.
- Never delete, skip or weaken a test to make it pass.
- Do not rewrite working features or change the visual design unless the plan asks for it.
- Ask before adding a dependency. Say what it is for and whether it is maintained.

## Money
- In Dart and SQLite, money is an integer number of minor units (paise). Never `double`.
- In Postgres, money stays `NUMERIC(14,2)`. Convert only at the data boundary, with one tested converter.

## Supabase safety (live database with real data, no staging)
These rules override anything in `ANTIGRAVITY_PLAN.md` that mentions staging, Docker, the Supabase CLI or a local database.
- You never connect to the database and never run commands against it. The owner runs SQL by hand in the Supabase SQL Editor.
- The owner is a beginner. Explain each step in simple words and wait for confirmation.
- Never ask the owner to run an old migration or helper SQL file on the live database. Some of them delete rows.
- Each change is one small new script, wrapped in `begin;` and `commit;`, with a matching rollback script.
- Allowed without extra approval: new tables, new nullable columns, new indexes.
- Forbidden: DROP TABLE, DROP COLUMN, TRUNCATE, DELETE, changing column types, renaming.
- Changes to existing rows, policies, functions, triggers or constraints: explain what could break and get explicit approval first.
- Before every script, remind the owner to take a fresh data export.
- Test the app only with a separate test account, never the owner's real account.
- Apply the `aal2` policy last, to one table first, and test sign-in before the rest.
- Before replacing an Edge Function, have the owner save a copy of the deployed code.
- Every new table needs RLS and ownership policies in the same script.
- The service role key is used only inside Edge Functions. Never put it in the app, the repo or chat.
- Say which database tests could not be run.

## Secrets and privacy
- No hardcoded URLs, keys or DSNs in code or workflows.
- Never commit `.env`, keystores, database dumps or real user data.
- Never log amounts, notes, merchant names, bank messages or tokens.

## Code quality
- UI, state and data access stay separate. Widgets do not call Supabase or SQLite directly.
- No empty catch blocks. Handle the error or report it.
- New files should normally stay under 400 lines.
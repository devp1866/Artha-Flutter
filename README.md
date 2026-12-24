# Artha

**Offline-first personal finance, cash flow, receipt OCR, and split-ledger app built with Flutter and Supabase.**

[![Version](https://img.shields.io/badge/version-1.0.6%2B3-0F172A?style=flat-square)](pubspec.yaml)
[![Flutter](https://img.shields.io/badge/Flutter-3.47.6%20%7C%20Dart%20%3E%3D3.0-02569B?style=flat-square&logo=flutter)](pubspec.yaml)
[![Android](https://img.shields.io/badge/Android-SDK%2021%E2%80%9336-3DDC84?style=flat-square&logo=android)](android/app/build.gradle.kts)
[![iOS](https://img.shields.io/badge/iOS-15.5%2B%20%7C%20WidgetKit%20%7C%20SwiftPM-000000?style=flat-square&logo=apple)](ios/Podfile)
[![Backend](https://img.shields.io/badge/Supabase-Postgres%20RLS%20%7C%20Edge%20Functions-3ECF8E?style=flat-square&logo=supabase)](supabase/)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

---

## Overview

Artha (`v1.0.6+3`) is an offline-first personal finance app built with **Flutter**, **Riverpod**, **GoRouter**, **SQLCipher-encrypted SQLite** (`ArthaLocalDb`), native **Android AppWidgets** / **iOS WidgetKit**, and **Supabase** (PostgreSQL with Row Level Security, MFA `aal2` enforcement policies, and Deno Edge Functions).

### Key Capabilities
- **Integer Minor-Unit Money (`Money`):** All Dart arithmetic and SQLite columns store money as integer paise/minor units (no `double` drift), while Postgres keeps `NUMERIC(14,2)` with boundary-only conversion. Equal bill splits distribute remainder paise deterministically.
- **Accounts & Payment Methods (5A):** Track `Cash`, `UPI`, `Bank`, `Card`, and `Wallet` with archive-instead-of-delete, last-used memory, composite `(user_id, account_id)` foreign-key ownership checks, monthly spend breakdown, and History filtering.
- **Income & Cash Flow (5B):** Offline-first income log with one-tap **Repeat last salary**, monthly income/spent/balance/savings rate card, and **Safe to spend today** (`max(0, limit - spent - unpaidBillsDue) / daysLeftIncludingToday`), avoiding double-counting already-logged bills and keeping friend repayments out of income.
- **Share to Artha (5C, Android):** Accepts shared bank/UPI SMS text and payment screenshots via a first-party Kotlin `ACTION_SEND` bridge (zero SMS permissions, zero third-party share plugins). Parses debits, credits, and UPI success screenshots (GPay/PhonePe/Paytm/BHIM), rejects OTPs and promotional spam, warns about ±1-day duplicates, holds items while locked/signed out, never auto-saves, and deletes temp image files after review.
- **Isolated Demo Mode (5D):** **"Try with sample data"** on the login screen seeds 3 months of sample data inside a separate `artha_demo.db` SQLite file with Supabase sync, AI calls, notifications, and home-widget updates disabled; **Exit Demo** wipes the demo file.
- **Quick Add, Home & Localization (5E):** 3-step Quick Add sheet (amount → merchant-history suggested category → save), simpler default Home layout (Hero, Cash Flow, Recent Activity on; extra cards opt-in), and Flutter `gen-l10n` support for **English (`en`)**, **Hindi (`hi`)**, and **Gujarati (`gu`)**.
- **On-Device Receipt OCR & Ask Artha:** ML Kit text recognition with spatial Y-row parsing, deterministic local analytics engine, and opt-in Gemini cloud tips (`generate-insights` Edge Function with `aal2`, daily quota, 8 KB cap, and user currency).
- **Security & Privacy:** SQLCipher local DB + Keystore/Keychain session storage, `android:allowBackup="false"`, TOTP 2FA + restrictive `aal2` RLS policies, biometric lock with foreground inactivity timer, `AppSwitcherPrivacyVeil`, scrubbed Sentry reporting, AES-256-GCM encrypted backups (PBKDF2-HMAC-SHA256, 600,000 iterations, off the UI thread; legacy v1 read-only decrypt retained), and re-authenticated server-side account deletion (`delete-account`).

---

## Screenshots

| Home & Cash Flow | Quick Add & Split | Accounts & History | Share to Artha Review | Demo Mode |
|---|---|---|---|---|
| _TODO: add screenshot_ | _TODO: add screenshot_ | _TODO: add screenshot_ | _TODO: add screenshot_ | _TODO: add screenshot_ |

---

## Architecture

```mermaid
flowchart TB
    subgraph Client["Flutter Client (Dart 3 / Riverpod / GoRouter)"]
        UI["Feature Screens\n(Home, Expenses, History, Accounts, Income, Ledger, Insights, Share Review, Settings)"]
        Repos["Repository Interfaces\n(IExpenseRepository, IAccountRepository, IIncomeRepository, ...)"]
        Sync["OfflineSyncService\n(Single-flight mutex, coalescing, JWT refresh retry, conflict check)"]
        LocalDB["ArthaLocalDb v4 (SQLCipher)\n+ artha_demo.db (Demo Mode)"]
        Sec["Security & Privacy\n(SecureStorage, AppLock, Privacy Veil, Sentry Scrubber, AES-256-GCM)"]
    end

    subgraph Native["Native Platform Bridges"]
        AndroidBridge["Android MainActivity.kt\n(Haptics + ACTION_SEND Share Bridge)"]
        Widgets["Native Widgets\n(5 Android AppWidgets + iOS WidgetKit)"]
        MLKit["On-Device ML Kit OCR"]
    end

    subgraph Backend["Supabase Cloud"]
        PG["PostgreSQL + RLS + restrictive aal2\n(NUMERIC(14,2), updated_at triggers, composite FKs)"]
        EdgeAI["generate-insights\n(aal2, 10/day UTC quota, 8 KB cap)"]
        EdgeDel["delete-account\n(aal2, 10-min re-auth, storage + cascade delete)"]
    end

    UI --> Repos
    UI --> Sec
    Repos <--> Sync
    Repos <--> LocalDB
    Sync <-->|JWT + RLS| PG
    AndroidBridge --> UI
    UI --> Widgets
    UI --> MLKit
    UI -->|Opt-in aggregates| EdgeAI
    Sec -->|Re-authenticated request| EdgeDel
```

---

## Try Demo Mode (No Account Needed)

1. Launch Artha.
2. On the login screen, tap **Try with sample data**.
3. Explore 3 months of pre-seeded sample accounts, incomes, expenses, ledger entries, recurring bills, and subscriptions.
4. Tap **Exit Demo** on the top banner to wipe `artha_demo.db` and return to the login screen.

---

## Setup from a Clean Clone

### Prerequisites
- **Flutter SDK:** `3.47.6` (pinned in CI workflows)
- **Android:** JDK 17, Android SDK (`compileSdk 36`, `targetSdk 36`)
- **Supabase:** Project with migrations in `supabase/migrations/` applied and `GEMINI_API_KEY` set for `generate-insights`
- **Linux test runner (optional):** `libsqlite3-dev` for `sqflite_common_ffi`

### Steps
```bash
git clone https://github.com/devp1866/Artha-Flutter.git
cd Artha-Flutter
cp .env.example .env
# Fill SUPABASE_URL, SUPABASE_ANON_KEY, and optional SENTRY_DSN in .env

flutter pub get
flutter analyze --fatal-infos
flutter test --no-pub test/unit/ test/widget_test.dart
```

Run the app on a connected device/emulator:
```bash
flutter run
```

*(Release builds require explicit secrets via `--dart-define` / CI environment; workflows fail loudly if required secrets are missing.)*

---

## Workflows (`.github/workflows/`)

| Workflow | Trigger | Purpose |
|---|---|---|
| [`ci.yml`](.github/workflows/ci.yml) | Push / PR to `main`/`master` | `flutter analyze --fatal-infos`, unit + widget tests (`test/unit/`, `test/widget_test.dart`), iOS plist/PrivacyInfo/SwiftPM preflight checks, Android debug build check, and `supabase_db_tests` (`supabase start` → `supabase test db` → `supabase stop`). |
| [`release_android.yml`](.github/workflows/release_android.yml) | Manual / release | Builds signed Android release APK/AAB with `-PrequireReleaseSigning=true` and explicit `environment` secrets (no hardcoded URLs/keys). |
| [`build_ios.yml`](.github/workflows/build_ios.yml) | Manual / release | Builds unsigned iOS IPA on `macos-15` using hybrid SwiftPM + CocoaPods and explicit `environment` secrets (App Store signing/TestFlight is not configured). |

---

## Testing & Verification

- **20 unit test suites + widget tests (`168` passing tests):** covering `Money` arithmetic & splits, SQLite v1→v2→v3→v4 migrations, offline queue coalescing & sync conflicts, `SentryService` scrubbing, `AppError` classification, repository interfaces, encrypted backup v2 (AES-256-GCM) & legacy v1 decrypt, Share-to-Artha parsing & duplicate detection, Demo Mode isolation, `en`/`hi`/`gu` localization with large text scaling, and Phase 6 release checks.
- **Integration test:** [`integration_test/offline_sync_flow_test.dart`](integration_test/offline_sync_flow_test.dart) (run on a device/emulator with `flutter test integration_test/offline_sync_flow_test.dart`).
- **RLS / pgTAP tests:** [`supabase/tests/database/rls_tenancy.test.sql`](supabase/tests/database/rls_tenancy.test.sql) (21 assertions covering tenant isolation, composite FK cross-user `account_id` rejection, and `aal1`/`aal2` enforcement; runs in CI via `supabase_db_tests`).
- **Live RLS smoke test:** [`test/rls_test.dart`](test/rls_test.dart) visibly skips without `.env` credentials and fails on network/DNS/5xx errors (only SQLSTATE `42501` counts as RLS denial).

---

## Store Readiness Docs

- Google Play checklist, Data safety mapping, and web account-deletion text: [`docs/GOOGLE_PLAY_CHECKLIST.md`](docs/GOOGLE_PLAY_CHECKLIST.md)
- Ready-to-host HTML account-deletion page: [`docs/delete-account.html`](docs/delete-account.html)

---

## Known Limitations

- **iOS signing / TestFlight & Share Extension:** Not configured (no paid Apple Developer account); Share to Artha is Android-first.
- **Human translation review:** Hindi (`app_hi.arb`) and Gujarati (`app_gu.arb`) strings are initial drafts marked `REVIEW:` and legacy screens still contain hardcoded English labels awaiting a follow-up migration sweep.
- **PDF export parity:** CSV export includes `Account` and optional `incomes`; PDF report layout has not yet been updated for accounts/incomes.
- **Demo Mode provider coverage:** `Expense`, `Account`, and `Income` repositories route directly to `artha_demo.db`; other sub-screens (ledger, recurring, subscriptions, budgets, custom categories) still require demo repository adapters before full offline showcase editing.
- **Exact alarm scheduling removed:** Notifications use Android inexact alarms (`inexactAllowWhileIdle`) to comply with Google Play exact-alarm policy, so delivery may shift slightly during Doze mode.
- **Live DB migrations & native builds:** SQL migrations (`20261223000003`–`000006`), Edge Function redeployments (`generate-insights`, `delete-account`), Android Kotlin/Gradle release builds, and on-device testing must be verified by the maintainer before store launch.

---

## License

Released under the [MIT License](LICENSE).

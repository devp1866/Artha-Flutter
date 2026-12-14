# Artha

**Enterprise-Grade, Offline-First Personal Finance, Receipt Intelligence & Split Ledger Platform**

[![Version](https://img.shields.io/badge/version-1.0.3%2B1-0F172A?style=flat-square)](pubspec.yaml)
[![Flutter](https://img.shields.io/badge/Flutter-3.x%20%7C%20Dart%20%3E%3D3.0-02569B?style=flat-square&logo=flutter)](pubspec.yaml)
[![iOS](https://img.shields.io/badge/iOS-15.5%2B%20%7C%20WidgetKit%20%7C%20SwiftPM-000000?style=flat-square&logo=apple)](ios/Podfile)
[![Android](https://img.shields.io/badge/Android-SDK%2021%E2%80%9336%20%7C%20AGP%209.1.1-3DDC84?style=flat-square&logo=android)](android/app/build.gradle.kts)
[![Backend](https://img.shields.io/badge/Supabase-Postgres%20RLS%20%7C%20Edge%20Functions-3ECF8E?style=flat-square&logo=supabase)](supabase/)
[![CI](https://github.com/devp1866/Artha-Flutter/actions/workflows/ci.yml/badge.svg)](.github/workflows/ci.yml)

---

## Executive Summary

**Artha** (`v1.0.3+1`) is a production-engineered personal finance platform built with **Flutter**, **Riverpod**, **SQLite**, **SwiftUI WidgetKit**, **Kotlin AppWidgets**, and **Supabase (PostgreSQL RLS + Deno Edge Functions)**.

Unlike basic expense-logging apps that rely on floating-point arithmetic, unindexed flat caches, or naive cloud LLM wrappers, Artha implements fixed-point financial precision (`CurrencyDecimal`), indexed local SQLite storage with dead-letter sync recovery, on-device spatial receipt OCR, guardrailed hybrid deterministic/Gemini analytics, client-side authenticated encrypted backups, and zero-trust multi-tenant isolation.

---

## Table of Contents

- [Engineering Differentiators](#engineering-differentiators)
- [System Architecture](#system-architecture)
- [Core Functional Modules](#core-functional-modules)
- [Native Home Screen Widgets (iOS & Android)](#native-home-screen-widgets-ios--android)
- [Security, Privacy & Compliance Posture](#security-privacy--compliance-posture)
- [Backend Schema, Edge Functions & Precision SQL](#backend-schema-edge-functions--precision-sql)
- [CI/CD & App Store / Play Readiness](#cicd--app-store--play-readiness)
- [Local Development & Build Setup](#local-development--build-setup)
- [Project Structure](#project-structure)
- [Verification & Testing](#verification--testing)
- [Author](#author)

---

## Engineering Differentiators

Most consumer expense trackers stop at CRUD forms and pie charts. Artha ships with production systems typically found in institutional fintech products:

| Capability | Typical Expense Tracker | Artha Implementation | Source |
|---|---|---|---|
| **Monetary Precision** | IEEE-754 `double` drift on splits & totals | `BigInt`-backed `CurrencyDecimal` (4-decimal internal scaling, half-up rounding) + PostgreSQL `NUMERIC(14,2)` | [currency_decimal.dart](lib/core/utils/currency_decimal.dart) |
| **Inline Arithmetic** | External calculator required | Expression parser (`+`, `-`, `*`, `/`, `×`, `÷`) embedded directly in the fintech keypad | [math_evaluator.dart](lib/core/utils/math_evaluator.dart) |
| **Offline Persistence** | Full-blob JSON overwrites in `SharedPreferences` | WAL-enabled indexed SQLite (`ArthaLocalDb`) with composite indexes + `offline_queue` + `failed_mutations` dead-letter recovery | [artha_local_db.dart](lib/core/database/artha_local_db.dart) |
| **Receipt Scanning** | Server-side image upload & retention | On-device ML Kit OCR + Y-row spatial column clustering (separates GSTIN/phone/discounts from payable totals; zero thumbnail storage) | [receipt_ocr_service.dart](lib/core/services/receipt_ocr_service.dart) |
| **AI Insights ("Ask Artha")** | Unbounded chat forwarding raw user prompts | Deterministic local solver + scope guardrail filter (`AskArthaGuardrail`) + stateless Gemini Interactions API (`store: false`) with automatic model fallback | [ask_artha_engine.dart](lib/features/insights/services/ask_artha_engine.dart) |
| **Backup Portability** | Plaintext JSON / CSV only | Authenticated encryption via **PBKDF2-HMAC-SHA256** (10k iterations) + SHA-256 CTR + **Encrypt-then-MAC** tamper verification | [backup_crypto.dart](lib/core/utils/backup_crypto.dart) |
| **Bank / UPI Parsing** | Manual typing or brittle regex | Local alert & NL snippet parser rejecting OTPs and URLs while extracting amount, merchant & category hints | [transaction_text_parser.dart](lib/core/utils/transaction_text_parser.dart) |
| **Privacy in Multitasking** | Visible balance in OS App Switcher | Frosted `AppSwitcherPrivacyVeil` immediately overlays sensitive screens on `inactive` / `paused` / `hidden` lifecycle states | [app_switcher_privacy_veil.dart](lib/features/auth/widgets/app_switcher_privacy_veil.dart) |
| **Native Widget Sync** | Static zero widgets or stale OS polling | Atomic App Group JSON container (`group.com.artha.artha`) + `CFPreferences` + `WidgetCenter` reloads (iOS) & `home_widget` bridges (Android) | [AppDelegate.swift](ios/Runner/AppDelegate.swift) |
| **Account Deletion** | Soft-delete or orphaned rows | Re-authenticated GDPR cascade deleting all 14 user tables in reverse FK order, storage objects, and `auth.users` | [delete-account](supabase/functions/delete-account/index.ts) |

---

## System Architecture

```mermaid
flowchart TB
    subgraph Client["Flutter Client (Dart 3 / Riverpod / GoRouter)"]
        UI["Feature Modules\n(Home, Expenses, History, Insights, Ledger, Settings)"]
        Calc["Precision & Parsers\n(CurrencyDecimal, MathEvaluator, ReceiptOcrParser, TransactionTextParser)"]
        AuthSec["Security Layer\n(Biometrics, TOTP 2FA, Auto-Logout, Privacy Veil)"]
        Sync["Sync Engine\n(OfflineSyncService + Retry / Dead-Letter Queue)"]
        SQLite["ArthaLocalDb\n(Indexed SQLite WAL)"]
    end

    subgraph Native["Native Platform Extensions"]
        iOSW["iOS WidgetKit Extension\n(ArthaWidgets.appex / SwiftUI)"]
        AndroidW["Android AppWidgets\n(5 Kotlin Widget Providers)"]
        MLKit["On-Device ML Kit OCR\n(SwiftPM on iOS / Native on Android)"]
    end

    subgraph Cloud["Supabase Cloud & AI Gateway"]
        PG["PostgreSQL + RLS\n(NUMERIC(14,2) + Cross-Tenant Isolation)"]
        EdgeInsights["Edge Function: generate-insights\n(Gemini Interactions API + Fallback)"]
        EdgeDelete["Edge Function: delete-account\n(Re-Auth GDPR Cascade Wipe)"]
    end

    UI --> Calc
    UI --> AuthSec
    UI <--> Sync
    Sync <--> SQLite
    Sync <-->|JWT + RLS| PG
    UI -->|Device Container / home_widget| iOSW
    UI -->|home_widget Bridge| AndroidW
    Calc <--> MLKit
    UI -->|Guardrailed Anonymized Metrics| EdgeInsights
    AuthSec -->|Verified Re-Auth Cascade| EdgeDelete
```

---

## Core Functional Modules

### 1. Precision Expense Logging, Presets & Smart Capture
- **Fintech Keypad & Split Entry**: Supports inline math evaluation (`MathEvaluator`), custom/quick expense presets (`quick_preset_strip.dart`), merchant autocomplete (`merchant_autocomplete_bar.dart`), and multi-tag assignment.
- **Equal & Custom Expense Splits**: Divides bills across participants using cent-exact calculations (`ExpenseSplitData`), automatically linking friend shares to the Personal Ledger (`split_reimbursement_provider.dart`).
- **On-Device Spatial Receipt OCR**: Uses `google_mlkit_text_recognition` (`^1.0.3`) via camera or gallery (`image_picker`). `ReceiptOcrParser` groups text blocks by visual Y-coordinate row overlap so left-aligned labels (`GRAND TOTAL`, `NET PAYABLE`) match right-aligned amounts (`1,245.50`), extracts tax/subtotal/dates/merchant hints, assigns a confidence tier (`high` / `medium` / `low`), and surfaces offline caution banners cleanly.
- **Bank/UPI & Catch-Up Logging**: `parseTransactionText` parses bank debit alerts or concise natural-language strings (e.g., `"450 lunch swiggy"`) while filtering OTP/URL false positives; **Catch-Up Mode** (`catch_up_screen.dart`) detects missed logging days and provides rapid past-day entry shortcuts.

### 2. Predictive Insights & Guardrailed "Ask Artha"
- **Insight Computation Engine** ([insight_computation_service.dart](lib/features/insights/providers/insight_computation_service.dart)):
  - Calculates trailing 3-month burn-rate forecasts incorporating uncaptured active subscriptions with a 10% pace tolerance window.
  - Builds 5-pillar **Financial Health Scores** (Budget Adherence, Logging Consistency, Spend Consistency, Monthly Trend, Budget Coverage).
  - Generates day-of-week averages, weekly heatmaps, category drilldowns, month comparisons, and monthly recaps (`InsightCache`).
- **Ask Artha Assistant** ([ask_artha_engine.dart](lib/features/insights/services/ask_artha_engine.dart)):
  - **Pre-Filter Guardrail**: Rejects vague single-token inputs, trivia, code prompts, and investment advice with a deterministic scope warning.
  - **On-Device Deterministic Solver**: Resolves personal spend totals, top categories, merchant lookups, remaining budget, daily allowance, and upcoming subscription bills completely locally.
  - **Cloud Enrichment**: Sends strictly anonymized aggregate metrics to the `generate-insights` Edge Function (`gemini-4-hydrogen` primary, `gemini-3.8-flash` & `gemini-3.5-flash-lite` fallbacks) over Google's Interactions API (`store: false`).
- **Year-in-Review**: Multi-slide annual financial recap rendered cleanly at `3.0x` pixel ratio for sharing while respecting Privacy Mode masking.

### 3. Personal Debt Ledger & Recurring Lifecycle
- **People & Balances Ledger**: Tracks receivable/payable balances per contact with monogram avatars, interactive settlement flows, and templated **WhatsApp payment reminders** (`whatsapp_reminder_sheet.dart`).
- **Subscriptions & Recurring Expenses**: Supports pause/resume (`is_active`), 7-day upcoming bill timelines, automated overdue/due processing, and subscription price-change tracking (`previous_amount`, `amount_changed_at`).

### 4. Reporting, Multi-Currency & Modular Home
- **Excel & CSV Batch Import**: Previews and ingests `.xlsx`, `.xls`, and multi-file `.csv` statements with import job history tracking (`ManageImportsScreen`).
- **Unicode PDF Statement Export** ([report_service.dart](lib/core/services/report_service.dart)): Generates formatted PDF statements containing category breakdowns, ledger balances, and itemized expenses with Google `NotoSans` Unicode font support (falling back cleanly to Helvetica + ASCII currency codes when offline).
- **Locale-Aware Multi-Currency**: Supports `USD`, `EUR`, `GBP`, `INR` (Indian Lakhs/Crores grouping), `JPY`, `AUD`, and `CAD`, automatically inferred from device locale (`inferCurrencyFromLocale`) with one-tap Privacy Mode masking (`••••••`).
- **Customizable Home Layout**: Reorderable and toggleable sections (`heroSummary`, `alerts`, `topCategories`, `quickPresets`, `recentActivity`).

---

## Native Home Screen Widgets (iOS & Android)

Artha includes **5 live home screen widgets** on both platforms (`Small` and `Medium` sizes on iOS WidgetKit; dedicated native providers on Android):

| Widget | Display Scope | iOS WidgetKit (`ArthaWidgets.swift`) | Android Provider (`com.artha.app`) |
|---|---|---|---|
| **Monthly Spend** | Active month spend vs budget status | Included | [ArthaWidget.kt](android/app/src/main/kotlin/com/artha/app/ArthaWidget.kt) |
| **Quick Actions** | Deep links to Add Expense, Split, Ledger, Insights | Included | [ArthaQuickAddWidget.kt](android/app/src/main/kotlin/com/artha/app/ArthaQuickAddWidget.kt) |
| **Budget Pulse** | Circular gauge & burn-rate pacing indicator | Included | [ArthaBudgetWidget.kt](android/app/src/main/kotlin/com/artha/app/ArthaBudgetWidget.kt) |
| **Personal Ledger** | Net debt balance & receivable/payable summary | Included | [ArthaLedgerWidget.kt](android/app/src/main/kotlin/com/artha/app/ArthaLedgerWidget.kt) |
| **Category Analytics** | Proportional top spending category bars | Included | [ArthaCategoryWidget.kt](android/app/src/main/kotlin/com/artha/app/ArthaCategoryWidget.kt) |

**iOS Sync Pipeline**: Dart invokes the native `com.artha.app/widget_native_sync` method channel in [AppDelegate.swift](ios/Runner/AppDelegate.swift), writing atomically to `artha_widget_data.json` inside the `group.com.artha.artha` App Group container, synchronizing `UserDefaults` + `CFPreferences`, and calling `WidgetCenter.shared.reloadAllTimelines()`.

---

## Security, Privacy & Compliance Posture

- **Multi-Factor Authentication & Biometrics**:
  - Hardware biometric gate (`Face ID` / `Touch ID` / Android biometrics via `local_auth`).
  - TOTP Authenticator enrollment & challenge flow (`totp_enroll_screen.dart`, `totp_verify_screen.dart`).
  - Configurable auto-logout inactivity lock (`auto_logout_provider.dart`, 15-minute default).
- **UI & Snapshot Protection**:
  - `PrivacyMode` masks monetary figures across screens, widgets, and Year-in-Review exports.
  - `AppSwitcherPrivacyVeil` blurs sensitive UI state whenever the app enters `inactive`, `paused`, or `hidden` states.
- **Cryptographic Portable Backups**:
  - `encryptBackupJson` / `decryptBackupEnvelope` derive 64-byte split encryption + MAC keys via **PBKDF2-HMAC-SHA256** (`10,000` iterations, `Random.secure()` 16-byte salt & IV), encrypt payloads with a keyed SHA-256 CTR stream cipher, and authenticate envelopes using **HMAC-SHA256 (Encrypt-then-MAC)**.
- **Apple Privacy Manifest & Permissions**:
  - [PrivacyInfo.xcprivacy](ios/Runner/PrivacyInfo.xcprivacy) declares `NSPrivacyTracking = false` and Required Reason APIs (`UserDefaults` `CA92.1`, `FileTimestamp` `C617.1`, `SystemBootTime` `35F9.1`, `DiskSpace` `E174.1`).
  - [Info.plist](ios/Runner/Info.plist) documents `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSFaceIDUsageDescription`, and `ITSAppUsesNonExemptEncryption = false`.
- **Re-Authenticated GDPR Deletion**:
  - `DeleteAccountDialog` verifies user credentials (password and/or verified TOTP factor or OAuth confirmation) before calling the `delete-account` Edge Function to purge user records, storage receipts, and `auth.users`.
- **Telemetry**: Sentry crash & error instrumentation configured in [sentry_service.dart](lib/core/services/sentry_service.dart).

---

## Backend Schema, Edge Functions & Precision SQL

### PostgreSQL Migrations (`supabase/migrations/`)
1. `20261028000000_schema_baseline.sql` — Baseline schema & multi-user entities.
2. `20261028000001_harden_cross_tenant_and_money.sql` — Cross-tenant RLS policies and `NUMERIC(14,2)` monetary column standardization.
3. `20261028000002_gdpr_delete_user_and_auth_cleanup.sql` — Server-side GDPR wipe & cascade triggers.
4. `20261129000001_upgrade_gemini_model.sql` — Updates `app_config.gemini_model` configuration.

### Supabase Edge Functions (`supabase/functions/`)
- **`generate-insights`**: JWT-authenticated endpoint querying `https://generativelanguage.googleapis.com/v1beta/interactions` (`Api-Revision: 2026-05-20`, `store: false`) with automatic fallback (`gemini-4-hydrogen` → `gemini-3.8-flash` → `gemini-3.5-flash-lite`).
- **`delete-account`**: Validates caller JWT via Supabase Admin client, deletes data in reverse foreign-key dependency order across `expense_tags`, `insights_cache`, `ledger_reminders`, `ledger_entries`, `ledger_people`, `recurring_expenses`, `expenses`, `categories`, `budgets`, `subscriptions`, `tags`, `import_jobs`, `user_entitlements`, and `profiles`, clears the `receipts` storage bucket folder, and deletes `auth.users`.

---

## CI/CD & App Store / Play Readiness

Two automated GitHub Actions workflows enforce continuous verification:

### 1. [ci.yml](.github/workflows/ci.yml) — Push & PR Quality Gates (`ubuntu-latest`)
- **`analyze_and_test`**: Installs `libsqlite3-dev`, sets up `.env`, runs `flutter analyze --fatal-infos`, and executes `flutter test test/unit/` (`103` unit tests).
- **`ios_pa_checks`**: Preflight validator verifying `ios/Podfile` (`15.5`), `Info.plist` App Store keys, `PrivacyInfo.xcprivacy` API reasons, `AppFrameworkInfo.plist` cleanliness, `Runner.xcscheme` XML integrity, `ArthaWidgets.appex` embedding, `FlutterGeneratedPluginSwiftPackage` Xcode integration, and `build_ios.yml` SwiftPM flags.
- **`android_build_check`**: Reclaims runner disk space and builds a debug APK (`flutter build apk --debug --no-tree-shake-icons`) on Temurin JDK 17 with Gradle `9.5.0` / AGP `9.1.1`.

### 2. [build_ios.yml](.github/workflows/build_ios.yml) — Automated iOS Build & Packaging (`macos-15`)
- Enables hybrid **Swift Package Manager + CocoaPods** (`flutter config --enable-swift-package-manager`), verifies `FlutterGeneratedPluginSwiftPackage/Package.swift` generation (`google_mlkit_text_recognition` + `google_mlkit_commons` via SwiftPM; `home_widget`, `flutter_local_notifications`, `printing` via CocoaPods), builds release AOT (`flutter build ios --release --no-codesign --no-tree-shake-icons`), packages `artha-test.ipa`, validates plists/privacy manifest/`ArthaWidgets.appex` inside the IPA, and uploads the `artha-test-ipa` artifact.

---

## Local Development & Build Setup

### Prerequisites
- **Flutter SDK**: `3.x` stable (`Dart >=3.0.0 <4.0.0`)
- **Android**: JDK 17, Android SDK (`compileSdk 36`), Gradle `9.5.0`, AGP `9.1.1`
- **iOS** *(macOS only)*: Xcode 15/16+, CocoaPods, Swift Package Manager enabled (`flutter config --enable-swift-package-manager`)
- **Supabase Project**: Configured database migrations and Edge Function secret `GEMINI_API_KEY`

### Quick Start

1. **Clone & Configure Environment**
   ```bash
   git clone https://github.com/devp1866/Artha-Flutter.git
   cd Artha-Flutter
   cp .env.example .env
   ```
   Populate `.env` with your project values:
   ```dotenv
   SUPABASE_URL=https://your-project.supabase.co
   SUPABASE_ANON_KEY=your-supabase-anon-key
   SENTRY_DSN=""
   ```

2. **Install Dependencies**
   ```bash
   flutter pub get
   ```

3. **Run Static Analysis & Unit Tests**
   ```bash
   flutter analyze --fatal-infos
   flutter test test/unit/
   ```
   *(On Linux, ensure `libsqlite3-dev` is installed for `sqflite_common_ffi` SQLite tests.)*

4. **Build Mobile Binaries**
   - **Android Release APK**:
     ```bash
     flutter build apk --release --no-tree-shake-icons
     ```
   - **iOS Unsigned Release Build (macOS)**:
     ```bash
     flutter config --enable-swift-package-manager
     flutter build ios --release --no-codesign --no-tree-shake-icons
     ```
   - **Automated Unsigned Test IPA (Sideloadly)**: Download `artha-test-ipa` from the **Actions** tab generated by `.github/workflows/build_ios.yml`.

---

## Project Structure

```text
Artha-Flutter/
├── .github/workflows/
│   ├── ci.yml                              # Analyze, FFI unit tests, iOS PA preflight, Android APK check
│   └── build_ios.yml                       # macOS-15 hybrid SwiftPM/CocoaPods IPA pipeline
├── android/
│   └── app/src/main/kotlin/com/artha/app/  # 5 native Android AppWidgets + MainActivity
├── ios/
│   ├── ArthaWidgets/                       # SwiftUI WidgetKit extension (Small & Medium)
│   ├── Flutter/                            # AppFrameworkInfo.plist & xcconfig overrides
│   ├── Runner/                             # AppDelegate native sync, Info.plist, PrivacyInfo.xcprivacy
│   └── Podfile                             # iOS 15.5+ hybrid CocoaPods config
├── lib/
│   ├── core/
│   │   ├── categories/                     # Canonical category definitions & icons
│   │   ├── database/                       # Indexed SQLite WAL store (ArthaLocalDb)
│   │   ├── providers/                      # Biometrics, auto-logout, currency, privacy, user state
│   │   ├── router/                         # GoRouter configuration & protected routes
│   │   ├── services/                       # OCR, sync engine, encrypted backup, PDF/CSV/Excel, notifications
│   │   ├── theme/                          # Luminous Finance design system & theme provider
│   │   ├── utils/                          # CurrencyDecimal, MathEvaluator, backup_crypto, parsers, formatters
│   │   └── widgets/                        # Privacy banners, sync integrity sheet, pickers, shimmers
│   └── features/
│       ├── analytics/                      # Budgets & Year-in-Review exportable recap
│       ├── auth/                           # Login, signup, TOTP 2FA, biometric overlay & privacy veil
│       ├── categories/                     # Custom category management
│       ├── expenses/                       # Keypad, split bills, presets, receipt scan review sheet
│       ├── history/                        # Paginated live history & behavioral Catch-Up Mode
│       ├── home/                           # Customizable modular dashboard & smart banners
│       ├── insights/                       # Burn-rate forecasts, health score, heatmaps & Ask Artha chat
│       ├── ledger/                         # Personal debt ledger, people, settlements & WhatsApp reminders
│       ├── onboarding/                     # Onboarding & initial currency/budget setup wizard
│       ├── settings/                       # Re-auth GDPR delete dialog, recurring bills, 2FA & imports
│       ├── shell/                          # Main shell & floating glass navigation bar
│       ├── subscriptions/                  # Subscription lifecycle & price-change alerts
│       └── tags/                           # Transaction tag management
├── supabase/
│   ├── functions/                          # Deno Edge Functions (generate-insights, delete-account)
│   ├── migrations/                         # Schema baseline, NUMERIC(14,2) RLS hardening, GDPR & AI config
│   └── tests/database/                     # SQL RLS tenancy verification suite
└── test/
    ├── rls_test.dart
    ├── widget_test.dart
    └── unit/                               # 14 unit test suites (SQLite, Ask Artha, OCR, Crypto, Budgets, etc.)
```

---

## Verification & Testing

Artha maintains **14 unit test suites (`103` test cases)** plus PostgreSQL RLS database tests:
- **Local Database & Migration**: Schema creation, composite index queries, paginated monthly filters, subscription price tracking, `SharedPreferences` → SQLite migration ([artha_local_db_test.dart](test/unit/artha_local_db_test.dart))
- **Monetary & Expression Precision**: `MathEvaluator` operator precedence & scaling ([math_evaluator_test.dart](test/unit/math_evaluator_test.dart)), `CurrencyFormatter` Indian Lakhs/Crores & Privacy Mode masking ([currency_formatter_test.dart](test/unit/currency_formatter_test.dart))
- **On-Device Receipt OCR**: Spatial Y-row alignment, GSTIN/phone filtering, localized dates ([receipt_ocr_parser_test.dart](test/unit/receipt_ocr_parser_test.dart))
- **Ask Artha Engine**: Scope guardrail rejections & offline deterministic ledger resolution ([ask_artha_engine_test.dart](test/unit/ask_artha_engine_test.dart))
- **Splits, Catch-Up & Insights**: Cent-exact bill splitting & missed-day detection ([phase2_split_and_catchup_test.dart](test/unit/phase2_split_and_catchup_test.dart)), multi-factor health scoring ([health_score_test.dart](test/unit/health_score_test.dart))
- **Backups, Recurring, Security & CI PA Preflight**: Encrypted backup round-trips ([phase3_backup_and_budgets_test.dart](test/unit/phase3_backup_and_budgets_test.dart)), iOS Privacy Manifest / SwiftPM / Gradle & live history checks ([phase3_security_recurring_currency_test.dart](test/unit/phase3_security_recurring_currency_test.dart))
- **Multi-Tenant Database Isolation**: Cross-tenant RLS checks in [rls_tenancy.test.sql](supabase/tests/database/rls_tenancy.test.sql) and [rls_test.dart](test/rls_test.dart)

---

## Author

- **GitHub**: [@devp1866](https://github.com/devp1866)

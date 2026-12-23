# Google Play Release, Data Safety & Account Deletion Checklist

Last reviewed: **2026-12-23**  
Application ID: **`com.artha.app`** (confirmed before first store upload)  
Current app version: **`1.0.4+2`**

> Official Google Play references:
> - Target API level requirements: https://support.google.com/googleplay/android-developer/answer/11926878
> - Understanding Google Play's Data safety section: https://support.google.com/googleplay/android-developer/answer/10787469
> - User account deletion requirements: https://support.google.com/googleplay/android-developer/answer/13327111

---

## 1. Build & Policy Pre-Flight

- [x] **Target API level:** `compileSdk = 36` and `targetSdk = 36` pinned in `android/app/build.gradle.kts` (meets Google Play's Android 16 / API 36 requirement for new apps and updates starting August 31, 2026).
- [x] **Exact alarm permissions removed:** `SCHEDULE_EXACT_ALARM` and `USE_EXACT_ALARM` removed from `AndroidManifest.xml`; notifications use `AndroidScheduleMode.inexactAllowWhileIdle`.
- [x] **No SMS permissions:** Share to Artha uses Android `ACTION_SEND` (`text/plain`, `image/*`) only; never requests `READ_SMS` or `RECEIVE_SMS`.
- [x] **No Android Auto Backup of secrets:** `android:allowBackup="false"`, `backup_rules.xml`, and `data_extraction_rules.xml` configured.
- [x] **Release signing & secrets:** `release_android.yml` builds with `-PrequireReleaseSigning=true` and fails loudly if Supabase/Sentry secrets are missing (zero hardcoded keys in workflows).
- [ ] **Generate and safely back up upload keystore** (`android/key.properties` is gitignored; never commit keystores).
- [ ] **Complete live end-to-end verification** using a separate test account (including Phase 3 `aal2` staged rollout, Phase 5 migration `20261223000006`, and redeployed Edge Functions `generate-insights` & `delete-account`).
- [ ] **Human-review Hindi & Gujarati translations** in `lib/l10n/app_hi.arb` and `lib/l10n/app_gu.arb` (all entries marked `REVIEW:`).
- [ ] **Host public Privacy Policy, Terms of Service, and Account Deletion URLs** (replace any placeholder contact address on your store listing with your real monitored support email).

---

## 2. Google Play Data Safety Form Checklist

Complete **Play Console > App content > Data safety** accurately so answers match actual behavior and your privacy policy:

| Data Category | Data Type | Collected? | Shared with 3rd Parties? | Purpose | Optional / Controls |
|---|---|---|---|---|---|
| Personal info | Email address | Yes | No (stored in Supabase Auth) | Account management, authentication, password recovery | Required for cloud account (not needed in Demo Mode) |
| Personal info | Display name | Optional | No | In-app greeting/profile display | User-editable |
| Financial info | User-entered expenses, incomes, budgets, accounts, subscriptions, recurring bills, ledger records | Yes | No — **unless** user opts into AI Insights (anonymized aggregates only) | Core app functionality & multi-device sync | Demo Mode uses local-only sample DB |
| Photos & videos | Receipt images / shared UPI screenshots | Processed **on-device only** via ML Kit OCR | No (temp files deleted after review; not uploaded unless user adds receipt storage) | Optional receipt/UPI autofill | Optional |
| App info & performance | Crash logs & diagnostics (Sentry, if `SENTRY_DSN` configured) | Yes (when enabled) | Sent to Sentry processor | Diagnostics & stability | Sensitive fields scrubbed (`SentryService`: amounts, notes, merchant names, phones, UPI IDs, emails, UUIDs, tokens, SMS text); `attachScreenshot = false` |
| Security practices | Data encrypted in transit | **Yes** | — | TLS/HTTPS to Supabase, Sentry, and Gemini API (via Edge Function) | Always enabled |
| Security practices | Data encrypted at rest on device | **Yes** | — | SQLCipher-encrypted SQLite (`ArthaLocalDb`) + Keystore-backed Supabase session | Always enabled on Android/iOS |
| Data deletion | Users can request account deletion | **Yes** | — | In-app (`Settings → Delete Account`) + public web link below | Re-authenticated server cascade via `delete-account` Edge Function |

### AI Feature Consent & Data Handling Disclosure
- AI insights (`generate-insights` Edge Function) are **strictly off by default** and require explicit user opt-in in Settings (`ai_insights_enabled`).
- Requests send only aggregated category/budget metrics (no raw notes, merchant names, personal ledger records, or account credentials), use the user's configured currency, enforce a 10-request/day UTC limit in Postgres, enforce an 8 KB payload cap, and call the Gemini Interactions API with `store: false`.
- Update your privacy policy and Data safety declaration to disclose Google (Gemini API) as a processor solely when AI Insights are opted in.

### Backups & Exports Disclosure
- Users can export portable CSV or JSON backups. Passphrase-protected backups use **AES-256-GCM** with **PBKDF2-HMAC-SHA256 (600,000 iterations)** run off the UI thread. Exported files leave Artha's encrypted sandbox when the user chooses a share target.

---

## 3. Ready-to-Host Web Account Deletion Page

Host the companion file [`docs/delete-account.html`](delete-account.html) at a public HTTPS URL (e.g. `https://<your-domain>/delete-account`), replace **`SUPPORT_EMAIL_HERE`** with your monitored email, and paste that URL into **Play Console > App content > Data safety > Delete account URL**.

### Plain-text summary (for privacy policy / Play Console)
> **Delete your Artha account and data**  
> You can permanently delete your Artha account directly inside the app under **Settings → Security & Privacy → Delete Account**. After confirming your identity (recent login and 2FA if enabled), Artha deletes your authentication record, all synced expenses, incomes, accounts, budgets, categories, tags, subscriptions, recurring bills, personal ledger entries, insights cache, AI quota records, and stored receipt files. Local cached data and home-screen widgets on your device are cleared immediately after server deletion succeeds.  
>  
> **Don't have the app installed?** Email **SUPPORT_EMAIL_HERE** from your registered Artha email address with the subject **"Account Deletion Request"**. Requests are processed after verifying ownership, and remaining account data is deleted within **7 days**.  
>  
> **Retention:** Encrypted backup files you personally exported to your device or cloud drive are controlled by you and must be deleted manually. Minimal anonymized crash/diagnostic logs (without amounts, notes, merchant names, or tokens) may remain under our crash-reporting provider's standard retention period.

---

## 4. iOS Signing & TestFlight
Skipped in Phase 6 because no paid Apple Developer account is configured. Unsigned IPA packaging remains available in `.github/workflows/build_ios.yml` for personal sideloading only.

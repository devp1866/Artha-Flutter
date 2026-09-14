# Artha — Production Readiness Pipeline
### 4-Phase Implementation Plan

> **Goal:** Take Artha from a solid MVP to a polished, production-ready personal finance app.  
> **Convention:** Each task lists the **exact files to touch** so implementation is unambiguous.

---

## PHASE 1 — Critical Bug Fixes & Security
> **Target:** All bugs that make the app broken, misleading, or insecure for production users.  
> **Estimated effort:** 1–2 days

---

### 1.1 · Multi-Currency Support *(High Impact)*

**Files to create:**
- `lib/core/providers/currency_provider.dart` — `StateNotifierProvider` backed by `SharedPreferences`. Stores ISO currency code (e.g. `"USD"`, `"INR"`, `"EUR"`).
- `lib/core/utils/currency_formatter.dart` — Single `formatCurrency(double amount, String code)` helper using `intl.NumberFormat.currency(locale: ..., symbol: ...)`.

**Files to modify:**
- `lib/features/settings/screens/settings_screen.dart` — Add a **Currency** `ListTile` under Preferences with a bottom sheet picker (searchable list of major currencies with flag emojis).
- `lib/features/home/screens/home_screen.dart` — Replace all `NumberFormat.currency(symbol: '\$')` with `ref.watch(currencyProvider)` + `formatCurrency()`.
- `lib/features/expenses/screens/add_expense_screen.dart` — Same replacement.
- `lib/features/insights/screens/insights_screen.dart` — Same replacement everywhere `fmt.format(...)` appears.
- `lib/features/subscriptions/screens/subscriptions_screen.dart` — Same.
- `lib/features/settings/screens/add_budget_screen.dart` — Same + prefix text.
- `lib/features/analytics/screens/year_in_review_screen.dart` — Same.

---

### 1.2 · Fix `_TransactionTile` Always `onTap = null`

**File:** `lib/features/home/screens/home_screen.dart`

- Change `const _TransactionTile({required this.expense}) : onTap = null;` to pass `onTap` properly.
- Wire the tile tap to open `AddExpenseScreen(existing: expense)` as a full-screen modal push.
- Add ripple/InkWell visual feedback so users know it's tappable.

---

### 1.3 · Fix Refresh Indicator (No-Op)

**File:** `lib/features/home/screens/home_screen.dart`

- Replace `onRefresh: () async {}` with:
  ```dart
  onRefresh: () async {
    ref.invalidate(monthlyExpensesProvider);
    ref.invalidate(homeBudgetsProvider);
    await ref.read(monthlyExpensesProvider.future);
  }
  ```

---

### 1.4 · Fix Budget Month Dropdown Showing "Month 1"

**File:** `lib/features/settings/screens/add_budget_screen.dart`

- Replace `Text('Month $m')` with `Text(DateFormat('MMMM').format(DateTime(0, m)))` in both DropdownMenuItem lists.

---

### 1.5 · Dynamic App Version (Remove Hardcode)

**Files:**
- `pubspec.yaml` — Add `package_info_plus: ^8.0.0` under dependencies.
- `lib/features/settings/screens/settings_screen.dart` — Replace hardcoded `'1.0.0'` subtitle with a `FutureBuilder` / `FutureProvider` reading `PackageInfo.fromPlatform()`.

---

### 1.6 · Friendly Error Messages (No Raw Stack Traces)

**Files:**
- `lib/features/home/screens/home_screen.dart` — `_ErrorView`: show `'Unable to load expenses. Pull down to retry.'` not `e.toString()`.
- `lib/features/subscriptions/screens/subscriptions_screen.dart` — Same pattern.
- `lib/features/ledger/screens/person_detail_screen.dart` — Replace `Text('Error: $e')` with a styled error + retry button.
- `lib/features/insights/screens/insights_screen.dart` — Line 64–66: replace raw error with friendly message.

---

### 1.7 · Security — Remove `.env` from Flutter Assets

**Files:**
- `pubspec.yaml` — Remove `.env` from `flutter.assets` section.
- `android/app/build.gradle` (or CI pipeline) — Inject secrets via `--dart-define-from-file=.env` at build time.
- `README.md` — Document the new setup process.

> [!CAUTION]
> This is the most impactful security fix. Bundling `.env` in assets means API keys are readable by anyone who extracts the APK.

---

### 1.8 · Re-auth Required Before Disabling 2FA

**File:** `lib/features/settings/screens/settings_screen.dart`

- When user toggles MFA off (`val == false`), show an `AlertDialog` requiring the user to type their password.
- Call `Supabase.instance.client.auth.signInWithPassword(email, password)` to verify before calling `mfa.unenroll()`.

---

### 1.9 · Hardcoded Route Strings → `AppRoutes` Constants

**File:** `lib/features/settings/screens/add_budget_screen.dart`

- Replace `context.go('/settings')` (lines 62, 93) with `context.go(AppRoutes.settings)`.

---

## PHASE 2 — UX Reliability & Feature Gaps
> **Target:** Remove friction from everyday use, close missing features users will immediately notice.  
> **Estimated effort:** 3–4 days

---

### 2.1 · Swipe-to-Delete + Edit Tap on All Transaction Tiles

**Files:**
- `lib/features/home/screens/home_screen.dart` — Wrap `_TransactionTile` in `Dismissible` (endToStart = delete with red background + trash icon). Show undo `SnackBar` with 3-second action window before committing delete. `onTap` → `AddExpenseScreen(existing: expense)`.
- `lib/features/history/screens/history_screen.dart` — Same `Dismissible` wrapper on history tiles. Already has an `onTap` path — verify it opens the edit screen correctly.

---

### 2.2 · Budget List + Edit + Delete Screen

**Files to create:**
- `lib/features/analytics/screens/budgets_screen.dart` — `BudgetsScreen`: a `ListView` of existing budgets grouped by month. Each card shows category name, budget amount, current spend, and a progress bar. `Dismissible` for delete. Tap → edit amount inline or push `EditBudgetScreen`.
- `lib/features/analytics/screens/edit_budget_screen.dart` — Simple edit form (amount only, category/month locked).

**Files to modify:**
- `lib/features/analytics/providers/budget_provider.dart` — Add `deleteBudget(String id)` and `updateBudget(Budget b)` methods to `BudgetRepository`.
- `lib/core/router/app_router.dart` — Register `/settings/budgets` route.
- `lib/features/settings/screens/settings_screen.dart` — Change "Monthly Budgets" tile to navigate to `/settings/budgets` (list) instead of directly to add screen.

---

### 2.3 · Subscription Cards — Days to Renewal + Urgency Colors

**File:** `lib/features/subscriptions/screens/subscriptions_screen.dart`

In `_SubscriptionCard.build()`:
- Calculate `daysLeft = subscription.nextRenewalDate.difference(DateTime.now()).inDays`.
- Show a chip: `"Renews in $daysLeft days"`.
- Color: `daysLeft <= 2` → `errorColor`, `daysLeft <= 7` → amber, else muted.
- Also show annual cost alongside monthly cost.

---

### 2.4 · Tag Filtering on History Screen

**File:** `lib/features/history/screens/history_screen.dart`

- Add a horizontal `FilterChip` row below the search bar for active tags.
- Read all unique tags from `ref.watch(allTagsProvider)`.
- When a tag chip is selected, add it to `historyFiltersProvider` and filter results to only expenses containing that tag.
- Update `history_paginated_provider.dart` to accept `selectedTagIds` in the filter model.

---

### 2.5 · Implement `_showPersonOptions` in Ledger

**File:** `lib/features/ledger/screens/person_detail_screen.dart`

- Implement the empty `_showPersonOptions()` method as a `showModalBottomSheet`.
- Options: **Edit Name/Emoji**, **Share Balance** (deep-link/QR), **Delete Person** (with confirmation, requires no unsettled entries or shows warning).

---

### 2.6 · Implement Partial Ledger Settlement

**File:** `lib/features/ledger/screens/person_detail_screen.dart`

- On each entry tile, add a "Settle" button that opens an amount input bottom sheet.
- If amount == full entry amount → mark entry as settled (existing logic).
- If partial → create a new offsetting `LedgerEntry` for the partial amount, updating the net balance accordingly.

---

### 2.7 · Recurring Expense — Show Next Occurrence Date

**File:** `lib/features/settings/screens/recurring_expenses_screen.dart`

- On each recurring expense tile, compute "Next on: {date}" based on `lastCreatedAt + frequency`.
- Show in subtitle with a `CalendarToday` icon.

---

### 2.8 · Notification Permission Rationale Bottom Sheet

**File:** `lib/core/services/notification_service.dart` + `lib/features/expenses/screens/add_expense_screen.dart`

- Before calling the OS permission dialog, show a custom bottom sheet:
  - Title: "Stay on top of your budget"
  - Body bullets: budget alerts, subscription renewals, ledger reminders
  - Two buttons: "Allow Notifications" → triggers OS dialog | "Not Now" → dismisses.
- Store a `'notification_rationale_shown'` key in SharedPreferences so the sheet only appears once.

---

### 2.9 · Onboarding — Interactive Setup Steps

**File:** `lib/features/onboarding/screens/onboarding_screen.dart`

Add two optional setup steps after the 3 info pages:
- **Step 4 (optional):** "Choose your currency" — picker with common currencies.
- **Step 5 (optional):** "Set a monthly budget" — amount input with keyboard.
- Add "Back" button when `_currentPage > 0`.
- Mark all new steps as skippable individually.

---

### 2.10 · Quick Theme Toggle in App Bar

**File:** `lib/features/shell/main_shell.dart`

- Add a sun/moon `IconButton` at the end of each screen's `AppBar` via a shared action builder, or add it to the shell's scaffold directly.
- Toggle between `ThemeMode.light` and `ThemeMode.dark` (skip system for this quick action).

---

## PHASE 3 — Insights Tab Full Redesign
> **Target:** Make the Insights screen genuinely useful, understandable, and visually excellent.  
> **Estimated effort:** 3–4 days

---

### 3.0 · Design Principles for the Redesign

1. **Tabbed layout** — Remove the long scroll. Replace with 3 tabs: `Overview`, `Trends`, `Categories`.
2. **Skeleton shimmer** — Each card loads independently with a shimmer placeholder.
3. **Info `ⓘ` tooltip on every metric** — A small `Icons.info_outline_rounded` button on each stat triggers a `Tooltip` or bottom sheet with a plain-English explanation.
4. **Contextual color coding** — Green = good, Amber = warning, Red = over budget.
5. **No double data fetch** — `geminiTipProvider` reads from `insightTipFutureProvider`, never re-computes.

---

### 3.1 · Create `InfoTooltipButton` Reusable Widget

**File to create:** `lib/core/widgets/info_tooltip_button.dart`

```dart
// Reusable ⓘ button that shows a friendly explanation in a bottom sheet
class InfoTooltipButton extends StatelessWidget {
  final String title;
  final String explanation;
  // Shows a modal bottom sheet with title + explanation text
}
```
Used on every insight metric card.

---

### 3.2 · Redesign Health Score Card

**File:** `lib/features/insights/screens/insights_screen.dart` → `_HealthScoreCard`

**Before:** Single card with score + 4 progress bars all stacked.

**After:**
- Large circular score gauge (arc progress indicator) with animated fill on load.
- Grade badge (A/B/C/D/F) with color-matched glow.
- Each sub-score has its own row with:
  - Label
  - `InfoTooltipButton` → plain-English explanation
  - Colored progress bar (green ≥70, amber ≥40, red <40)
  - Score percentage

**Info tooltips to add:**

| Metric | Plain-English Explanation |
|--------|--------------------------|
| Budget Adherence | "How well you stayed within the budget you set. 100% means you spent exactly at or under budget." |
| Logging Consistency | "How regularly you recorded expenses throughout the month. Higher = more days with at least one log." |
| Spend Consistency | "Whether your daily spending was steady or had big spikes. Steady spending is easier to predict and control." |
| Monthly Trend | "Whether you're spending more or less than previous months. Green means spending is going down." |

---

### 3.3 · Tabbed Insights Layout

**File:** `lib/features/insights/screens/insights_screen.dart`

Replace the `SingleChildScrollView` with a `DefaultTabController` + `TabBar` with 3 tabs:

**Tab 1 — Overview:**
- Month selector (stays at top, above tabs)
- `_HealthScoreCard` (redesigned, 3.2)
- `_AiInsightCard` (improved, 3.5)
- `_ForecastCard` (improved, 3.6)
- `_MonthComparisonCard` (improved, 3.7)

**Tab 2 — Trends:**
- `_HealthScoreTrendChart` (6-month line chart — stays as-is but gets `ⓘ`)
- `_SpendingLineChart` with duration selector (stays, improved)
- Weekly spending heatmap (NEW — 3.4)

**Tab 3 — Categories:**
- `_CategoryPieSection` (stays, improved legend)
- `_SpendingPatternsGrid` (redesigned, 3.8)
- Category bar chart (sorted by amount, horizontal bars)

---

### 3.4 · Weekly Spending Heatmap (New Widget)

**File:** `lib/features/insights/screens/insights_screen.dart` → new `_WeeklyHeatmap` widget

- A 7-column grid (Mon–Sun) showing average daily spend per day of week using color intensity.
- Darker cell = higher average spend on that day.
- Tapping a cell shows "Average spend on {day}: {amount}".
- `InfoTooltipButton` → "This shows which days of the week you tend to spend the most. Darker = more spending."

---

### 3.5 · Redesign AI Insight Card

**File:** `lib/features/insights/screens/insights_screen.dart` → `_AiInsightCard`

**Before:** Bullet list of plain text tips.

**After:**
- Each tip rendered as its own **Insight Chip Card**: icon + short headline + 1-line detail.
- Icons auto-selected based on tip content keywords (budget → `account_balance_wallet`, trend → `trending_down`, category → `category`).
- Loading state: shimmer skeleton (3 empty chip placeholders).
- Error state: soft grey card with "Insights unavailable" + retry button.
- Refresh icon stays but with a cooldown timer (don't re-call Gemini more than once per 10 minutes).

---

### 3.6 · Improve Forecast Card with `ⓘ`

**File:** `lib/features/insights/screens/insights_screen.dart` → `_ForecastCard`

- Add `InfoTooltipButton` → "Based on your spending pace so far this month, this is our estimate of what you'll spend by month-end. It updates daily."
- Show: Projected Total | Daily Rate | On-Track badge (green checkmark or red warning).
- Add a thin progress bar showing "current spend / projected spend" vs budget (if set).

---

### 3.7 · Improve Month Comparison Card with `ⓘ`

**File:** `lib/features/insights/screens/insights_screen.dart` → `_MonthComparisonCard`

- Add `InfoTooltipButton` → "Compares how much you spent this month vs the same time last month. Red arrow = spending more, green = spending less."
- Change arrows `↑ ↓` to `Icons.trending_up` / `Icons.trending_down` with color.
- Category breakdown rows: add mini delta bar (horizontal bar showing previous vs current).

---

### 3.8 · Redesign Spending Patterns Grid with `ⓘ` on Every Stat

**File:** `lib/features/insights/screens/insights_screen.dart` → `_SpendingPatternsGrid`

Replace flat `_PatternStat` widgets with interactive stat tiles. Each tile:
- Prominent value (large number/text)
- Label below
- `InfoTooltipButton` in the tile's top-right corner

| Stat | ⓘ Tooltip |
|------|-----------|
| Highest Spend Day | "The day of the week you historically spend the most money on. Consider planning purchases on other days." |
| Most Frequent Category | "The category you logged the most expenses in this month. Not necessarily the highest spend." |
| Total Transactions | "How many individual expenses you recorded this month." |
| Avg per Transaction | "Your typical expense size. If this is high, look at reducing big one-off purchases." |

---

### 3.9 · Fix Double Insight Computation

**File:** `lib/features/insights/screens/insights_screen.dart`

- `geminiTipProvider` currently calls `insightComputationServiceProvider.computeInsights()` independently.
- Change it to: `final insightData = await ref.watch(insightTipFutureProvider(month).future);`
- This eliminates the duplicate computation, saving processing time and Supabase reads.

---

### 3.10 · Move `trendDurationProvider` Out of Screen File

**File:** `lib/features/insights/providers/insight_provider.dart`

- Move `final trendDurationProvider = StateProvider<int>((ref) => 6);` from `insights_screen.dart` into `insight_provider.dart`.

---

## PHASE 4 — QA, Error Audit & Production Readiness Check
> **Target:** Ensure zero crashes, no regressions, all critical paths verified before release.  
> **Estimated effort:** 1 day

---

### 4.1 · Static Analysis & Compilation

```bash
# Run with zero warnings tolerance
flutter analyze --fatal-warnings

# Confirm clean build for each target
flutter build apk --release
flutter build ios --release --no-codesign
```

**Check for:**
- [ ] No `deprecated_member_use` warnings (`.withOpacity` → `.withValues`)
- [ ] No unused imports left from Phase 1–3 changes
- [ ] All `const` constructors are valid after new widget additions
- [ ] No `unawaited_futures` warnings

---

### 4.2 · Critical Path Walkthrough (Manual Testing Checklist)

#### Auth Flow
- [ ] Sign up → email confirmation → onboarding (currency + budget setup) → Home
- [ ] Sign in → MFA required → TOTP verify → Home
- [ ] Password reset → email link → UpdatePassword screen → success redirect
- [ ] Enabling 2FA → QR scan → verify code → success
- [ ] **Disabling 2FA → password re-entry prompt → confirm → success** *(new in Phase 1)*

#### Home Screen
- [ ] Pull-to-refresh triggers actual data reload *(fixed in Phase 1)*
- [ ] Tapping a transaction tile opens edit screen *(fixed in Phase 1)*
- [ ] Swiping left on tile shows delete with undo option *(new in Phase 2)*
- [ ] Budget bar updates after adding/editing an expense
- [ ] Month navigation (prev/next) loads correct data
- [ ] Rotating stat card shows all 3 pages correctly

#### Add / Edit Expense
- [ ] Amount validation: empty, negative, non-numeric → correct error messages
- [ ] Category auto-suggest fires after 500ms debounce, clears on manual select
- [ ] Custom category saves and reappears on next add
- [ ] Tags save and display correctly
- [ ] Future date blocked correctly
- [ ] Budget alert fires when crossing 80% / 100% threshold after save
- [ ] Home widget updates after save

#### Insights Tab *(Phase 3)*
- [ ] Tabs switch correctly (Overview / Trends / Categories)
- [ ] Skeleton loaders appear while data loads, then fade in
- [ ] Every `ⓘ` button opens a bottom sheet with the correct explanation
- [ ] Health score grade color matches score value
- [ ] AI insights card shows shimmer → loads tips → refresh works with cooldown
- [ ] Forecast card shows correct projection and on-track status
- [ ] Month comparison shows correct % change and direction colors
- [ ] Weekly heatmap renders all 7 days, tapping a cell shows spend amount
- [ ] No double computation of insight data *(verified via Sentry/console logs)*

#### History Screen
- [ ] Search debounces 400ms, filters correctly
- [ ] Date range filter (custom) works end-to-end
- [ ] Tag filter chips filter results correctly *(new in Phase 2)*
- [ ] Pagination loads more on scroll
- [ ] Swipe-to-delete on history tile works with undo

#### Subscriptions
- [ ] "Renews in X days" chip appears on each active card *(new in Phase 2)*
- [ ] Add/Edit subscription saves and refreshes list
- [ ] Inactive subscription section shows correctly
- [ ] Renewal notification is scheduled after add

#### Budget
- [ ] Budget list screen shows all active budgets *(new in Phase 2)*
- [ ] Edit budget amount works
- [ ] Delete budget with swipe removes and refreshes
- [ ] Progress bar on Home updates after budget delete/edit

#### Ledger
- [ ] Adding a person → adding entries → net balance computed correctly
- [ ] Partial settle creates a correct offsetting entry *(new in Phase 2)*
- [ ] Settle All marks all entries settled and resets balance
- [ ] Person options bottom sheet works: Edit Name, Share Balance, Delete *(new in Phase 2)*
- [ ] Reminders scheduled correctly

#### Settings
- [ ] Currency picker saves and app refreshes all currency displays *(new in Phase 1)*
- [ ] App version shows real version from package_info *(fixed in Phase 1)*
- [ ] Theme toggle (quick action) works and persists
- [ ] Biometric lock enable/disable persists across app restart
- [ ] Auto-logout fires after configured duration
- [ ] Notification settings toggles persist
- [ ] Delete Account: full wipe confirmed with re-auth prompt

---

### 4.3 · Provider & Memory Leak Audit

- [ ] Confirm all `autoDispose` providers are properly cancelled on screen pop
- [ ] Confirm `Timer` objects in `_RotatingStatCardState` and any new widgets are cancelled in `dispose()`
- [ ] Confirm `StreamSubscription` (`_authSub` in `main.dart`) is cancelled in `dispose()`
- [ ] No `ref.read()` inside `build()` (should be `ref.watch()`)
- [ ] `insightTipFutureProvider` family key equality working correctly (DateTime comparison)

---

### 4.4 · Sentry Error Verification

- [ ] Force-trigger each error path and confirm Sentry captures them (check Sentry dashboard)
- [ ] Confirm `attachScreenshot: false` is still set (financial data privacy)
- [ ] Verify `tracesSampleRate` is ≤ 0.1 (10%) for production
- [ ] Confirm no PII (email, amounts) appears in Sentry breadcrumbs

---

### 4.5 · Performance Spot-Check

- [ ] Home screen loads in < 1.5s on cold start after login
- [ ] Insights tab renders in < 2s (skeleton shown immediately)
- [ ] No jank (dropped frames) during tab switching and scroll
- [ ] `flutter build apk --analyze-size` — APK size reasonable (< 40MB)

---

### 4.6 · Pre-Release Production Checklist

- [ ] `.env` secrets removed from assets, CI pipeline injects via `--dart-define-from-file` *(Phase 1)*
- [ ] `debugLogDiagnostics: true` in `app_router.dart` → set to `false` for release
- [ ] Supabase URL and anon key point to **production** instance (not dev)
- [ ] Edge Function `delete-account` deployed to production Supabase
- [ ] `SENTRY_DSN` points to production Sentry project
- [ ] `GEMINI_API_KEY` is a restricted key (IP/referrer restricted in Google Cloud Console)
- [ ] App version in `pubspec.yaml` bumped (e.g. `1.1.0+4`)
- [ ] Privacy Policy and Terms of Service URLs are live and correct
- [ ] Support URL in Settings is correct and reachable
- [ ] Push notification icons (`@drawable/ic_notification`) tested on physical Android device
- [ ] iOS entitlements (biometric, notifications) declared in `Info.plist`
- [ ] Android permissions declared in `AndroidManifest.xml`
- [ ] App icon and splash screen render correctly on all tested device sizes

---

## Summary Timeline

| Phase | What | Files Changed | Duration |
|-------|------|---------------|----------|
| **Phase 1** | Critical Bugs + Security | ~15 files | 1–2 days |
| **Phase 2** | UX Reliability + Feature Gaps | ~12 files + 2 new | 3–4 days |
| **Phase 3** | Insights Tab Redesign | ~3 files + 2 new widgets | 3–4 days |
| **Phase 4** | QA, Error Audit, Launch Check | 0 code changes | 1 day |
| **Total** | | ~32 files touched | **8–11 days** |

---

*Artha Production Pipeline — September 2026 · Generated by Antigravity*

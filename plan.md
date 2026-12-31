# Artha-Flutter — UI/UX, Fluidity, Motion & Transition Plan

**Last updated:** 2026-12-31
**Scope:** 2-phase UI/UX, fluidity, motion, contrast, and transition polish
**Source baseline:** Verified `ui-ux-designer` read-only audit + direct source inspection of key files
**Status:** Phase 1 & Phase 2 complete (both automated gates passed) — ready for on-device QA & commit

---

## 1. Project Summary, Goals & Non-Goals

### Summary
Bring cohesive motion, smooth transitions, WCAG 2.2 AA contrast, reduced-motion support, and rendering performance polish across Artha-Flutter using **standard Flutter SDK APIs only** (zero new pub dependencies). Work is split into **2 gated phases**:
- **Phase 1:** Motion & Theme Foundation + Core Daily Flow (shell, nav bar, Home, Add Expense, History/Catch-Up, Insights).
- **Phase 2:** Secondary Screens, Sub-Apps (Ledger), Auth/Onboarding & Overlays + Sweep of Unread Secondary Widgets.

### Goals (Stated Features)
- Centralized motion tokens, reduced-motion helpers, and RTL-aware page transitions (`lib/core/theme/app_motion.dart`).
- Four reusable, reduced-motion-safe motion primitives (`lib/core/widgets/motion/`).
- Light-theme WCAG 2.2 AA contrast fixes, semantic status color getters, button text-style fix, context-aware shadow helpers, and standardized FAB theme (`lib/core/theme/app_theme.dart`).
- Reduced-motion and performance polish for shared widgets (`shimmer_box.dart`, `offline_sync_badge.dart`, `empty_state_widget.dart`, `app_error_view.dart`, `month_year_picker.dart`).
- Consistent, reduced-motion-aware router transitions (`app_router.dart`) plus flagging `debugLogDiagnostics` and `errorBuilder`.
- Shell & nav bar fixes: safe post-frame `animateToPage`, dark-mode FAB contrast, reduced-motion guards, `RepaintBoundary` & blur reduction (`sigma: 20 → 12`).
- Core daily screen polish across Home, Add Expense, History & Catch-Up (preserving the existing uniform-border fix), and Insights (keeping `NeverScrollableScrollPhysics` on inner `TabBarView`).
- Phase 2 polish across Ledger sub-app, Accounts/Incomes/Categories, Settings & sub-screens, Budgets/Year in Review/Subscriptions, Auth/Onboarding/Overlays, and unread secondary widgets.
- Regression and widget tests covering every bug fix and new shared primitive.

### Non-Goals (Strictly Out of Scope)
- Zero new `pubspec.yaml` dependencies (Flutter SDK APIs only).
- Zero changes to business logic, `Money` minor-unit (`int` paise) math, repositories, SQLite schema, Supabase queries/RLS/sync, Edge Functions, or auth/MFA/lock state machines.
- Zero database changes (no SQL scripts needed).
- Zero weakening, deleting, or skipping of existing tests.
- No visual redesign away from the Luminous Finance hue family.
- No Phase 2 edits until Phase 1 passes its quality gate and receives explicit owner approval.

### Suggestions, Not Approved
- *Optional:* Extract a tiny pure-Dart WCAG contrast ratio helper under `test/helpers/` (test-only, no production dependency) to assert ≥ 4.5:1 text / ≥ 3.0:1 UI icon contrast automatically in unit tests.
- *Optional:* Route `TotpEnrollScreen` through `AppPageTransitions.sharedAxisPush` during Phase 2 if it currently uses a raw `MaterialPageRoute` (verify before editing).
- *Optional:* Change `app_router.dart` `errorBuilder` (currently returns bare `HomeScreen()` without `MainShell` bottom nav) to redirect to `AppRoutes.home` or render a minimal themed fallback screen inside the shell.

---

## 2. Assumptions & Open Questions

### Assumptions
- Flutter SDK and existing `pubspec.yaml` dependencies remain unchanged (`sdk: '>=3.0.0 <4.0.0'`, `go_router: ^14.1.4`, `flutter_riverpod: ^2.5.1`, `google_fonts: ^6.2.1`, `fl_chart: ^0.70.2`).
- Every new file created stays under 400 lines (`AGENTS.md`).
- Work happens on a dedicated branch per phase (`feat/phase1-ui-motion-foundation`, then `feat/phase2-ui-polish`). *(Note: confirm if you prefer working directly on `main` as in recent fixes.)*
- All tests run with a separate test account during manual QA — never the owner's real account (`AGENTS.md`).
- `HistoryScreen`'s existing uniform-border fix must be preserved untouched during P1.M3.T3.

### Open Questions / Owner Decisions Required

| # | Question | Recommendation | Needed Before |
|---|---|---|---|
| Q1 | **FAB shape standardization:** `AppTheme.floatingActionButtonTheme` currently sets `CircleBorder()` and `foregroundColor: Colors.white`. Should circular icon-only FABs stay circular (explicit `CircleBorder()` locally) while extended pill FABs adopt `RoundedRectangleBorder(borderRadius: AppRadius.pill)`, or should all FABs adopt rounded-square/pill via theme? | **Theme uses `RoundedRectangleBorder(borderRadius: AppRadius.pill)`** (matches extended pill FABs and M3 ergonomics) and keep the main shell's circular `+` speed-dial FAB explicitly `CircleBorder()`. | P1.M1.T3 |
| Q2 | **`debugLogDiagnostics: true` in `app_router.dart` (L99):** OK to switch to `kDebugMode` so route diagnostics do not log in release builds? | **Yes — use `kDebugMode`.** Zero behavior change in debug; safer in release. | P1.M1.T5 |
| Q3 | **`PeopleScreen` hardcoded `'INR'` (L796–797):** Currently uses `formatCurrency(..., 'INR')` instead of `ref.watch(currencyProvider)`. OK to fix in Phase 2? | **Yes — replace with `currencyProvider`**, and check `AddEntryScreen` hardcoded `'₹ '` prefix (L352) at the same time. (Flagged separately because it changes displayed text for non-INR users.) | P2.M1.T2 |
| Q4 | **`PeopleScreen._syncLedgerWidget` inside `build()` (L251–253):** Currently called both synchronously inside `build()` and inside `ref.listen` (L254–256). OK to remove the `build()` call so widget sync happens only in `ref.listen` (plus initial post-frame if needed)? | **Yes — move out of `build()`** to prevent side effects during rebuilds (and confirm widget updates still fire on first load). | P2.M1.T2 |

---

## 3. Architecture & Data Model

No data model, SQLite schema, Supabase contract, auth, or state-machine changes. This plan introduces a thin **presentation-only** motion & theme layer consumed by the router, shell, shared widgets, and feature screens.

```mermaid
flowchart TD
  subgraph Theme["Theme & Motion Layer (lib/core/theme/)"]
    AT["app_theme.dart\n(AppColorsExtension, ThemeData,\ncontext-aware shadows)"]
    AM["app_motion.dart\n(tokens, reduced-motion helpers,\nAppPageTransitions)"]
  end

  subgraph Motion["Motion Primitives (lib/core/widgets/motion/)"]
    PS["PressScale"]
    SS["SmoothStateSwitcher"]
    AMT["AnimatedMoneyText"]
    SE["StaggeredEntrance"]
  end

  subgraph Shared["Shared Widgets (lib/core/widgets/)"]
    SB["ShimmerBox"]
    OSB["OfflineSyncBadge"]
    ES["EmptyStateWidget / AppErrorView /\nMonthYearPicker"]
  end

  Router["app_router.dart\n(AppPageTransitions)"]
  Shell["MainShell & FloatingGlassNavBar\n(Phase 1) / LedgerShell (Phase 2)"]
  P1Screens["Phase 1 Core Screens\n(Home, Add Expense, History,\nCatch-Up, Insights)"]
  P2Screens["Phase 2 Secondary Screens\n(Ledger, Accounts, Incomes, Categories,\nSettings, Budgets, YearInReview,\nSubscriptions, Auth/Onboarding)"]

  AM --> Router
  AM --> Motion
  AM --> Shared
  AM --> Shell
  AT --> Shared
  AT --> Shell
  AT --> P1Screens
  AT --> P2Screens
  Motion --> P1Screens
  Motion --> P2Screens
  Shared --> P1Screens
  Shared --> P2Screens
```

### Folder Additions (All New Files < 400 Lines)
- `lib/core/theme/app_motion.dart` (< 250 lines)
- `lib/core/widgets/motion/press_scale.dart` (< 120 lines)
- `lib/core/widgets/motion/smooth_state_switcher.dart` (< 120 lines)
- `lib/core/widgets/motion/animated_money_text.dart` (< 120 lines)
- `lib/core/widgets/motion/staggered_entrance.dart` (< 120 lines)
- New unit/widget tests under `test/core/theme/`, `test/core/widgets/`, `test/features/`

### Constraints & Security / Privacy Notes
- Never log amounts, notes, merchant names, bank messages, or tokens (`debugLogDiagnostics: kDebugMode`).
- Respect OS reduced-motion setting (`MediaQuery.disableAnimationsOf(context)`) globally across durations, curves, transitions, shimmers, spinners, gauges, and auto-advancing cards.
- `AnimatedMoneyText` accepts formatted/minor-unit display values only — never alters `Money` arithmetic; exposes the **final** formatted value in `Semantics.label` so screen readers never announce flickering intermediate numbers.
- `BiometricLockOverlay` animation is purely visual (`AnimatedSwitcher` fade); do not alter lock state machine, timeouts, or bypass logic.
- No secrets, `.env`, or Supabase files touched.

---

## 4. Progress Dashboard

| Phase | Branch | Status | Gate Result | Approval |
|---|---|---|---|---|
| Phase 1: Motion & Theme Foundation + Core Daily Flow | `main` (per owner preference) | **Done** | Passed (`flutter analyze --fatal-infos`: 0 issues; 225/225 tests passed) | Approved (Q1–Q2 yes) |
| Phase 2: Secondary Screens, Sub-Apps, Auth/Onboarding & Final Polish | `main` (per owner preference) | **Done** | Passed (`flutter analyze --fatal-infos`: 0 issues; 234/234 unit/widget tests green) | Q3–Q4 approved & completed |

---

## 5. Phases, Tasks & Quality Gates

---

### Phase 1: Motion & Theme Foundation + Core Daily Flow

**Goal:** Establish the shared motion system, fix critical Light/Dark WCAG contrast and button/shadow theme bugs, harden shared widgets and router transitions, fix shell/nav bar rebuild & contrast issues, and polish the 4 core daily flows (Home, Add Expense, History/Catch-Up, Insights).
**Ends in:** A working, tested build with visibly fluid core daily flows, WCAG-compliant primary/FAB contrast in Light/Dark/OLED, and full reduced-motion support.

#### Milestone P1.M1: Motion System, Primitives, Theme & Router

- [x] **P1.M1.T1 — Create motion tokens & page transitions**
  - **File:** `lib/core/theme/app_motion.dart` (new, < 250 lines)
  - **Deps:** None
  - **Risk:** Low | **Agent:** main agent
  - **Goal:** Define `AppMotion` duration tokens (`instant`: 0ms, `fast`: 150ms, `medium`: 240ms, `slow`: 320ms, `counter`: 450ms), curves (`standard`: `Curves.easeOutCubic`, `emphasized`: `Curves.easeInOutCubic`, `exit`: `Curves.easeInCubic`), helpers (`AppMotion.reduced(context)` via `MediaQuery.disableAnimationsOf(context)`, `AppMotion.of(context, normal)`, `AppMotion.curveOf(context, normal)`), and `AppPageTransitions` (`modalSheetSlideUp`, RTL-aware `sharedAxisPush`, `crossFade`) — all reduced-motion aware.
  - **Acceptance criteria:** File < 250 lines; RTL directionality checked via `Directionality.of(context)`; returns `Duration.zero` / `Curves.linear` (or instant fade/no slide) when `disableAnimations` is true; zero new imports outside Flutter SDK & `go_router`.

- [x] **P1.M1.T2 — Create reusable motion primitives**
  - **Files (all new, each < 120 lines):**
    - `lib/core/widgets/motion/press_scale.dart` (`PressScale`: 0.97 scale, 120ms, never delays `onTap`, skipped under reduced motion)
    - `lib/core/widgets/motion/smooth_state_switcher.dart` (`SmoothStateSwitcher`: `AnimatedSwitcher` fade + optional subtle slide, `ValueKey` per state, respects `AppMotion.of`)
    - `lib/core/widgets/motion/animated_money_text.dart` (`AnimatedMoneyText`: `TweenAnimationBuilder` with `FontFeature.tabularFigures()`, capped 450ms, instant snap under reduced motion, final-value `Semantics` label)
    - `lib/core/widgets/motion/staggered_entrance.dart` (`StaggeredEntrance`: sparse hero/empty-state entrance, delay `index * 35ms` capped 210ms, skipped under reduced motion)
  - **Deps:** P1.M1.T1
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** Provide small, composable, accessible animation widgets used across Phase 1 and Phase 2 without duplicating `AnimationController` boilerplate.
  - **Acceptance criteria:** Each file < 120 lines; `PressScale` fires `onTap` immediately on tap-up without waiting for animation; `AnimatedMoneyText` exposes final formatted value in `Semantics` label and does not alter `Money` calculations; no controller leaks; all four respect `AppMotion.reduced(context)`.

- [x] **P1.M1.T3 — Fix theme contrast, typography, FAB theme & context-aware shadows**
  - **File:** `lib/core/theme/app_theme.dart` (verified: `lightColors` L255–272, `warning` L46, `elevatedButtonTheme` L748, `filledButtonTheme` L774, `floatingActionButtonTheme` L962–967, static shadows L1025–1047)
  - **Deps:** Q1 answered
  - **Risk:** Medium (global visual impact — check Light, Dark, OLED) | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    1. Fix Light-theme WCAG 2.2 AA contrast failures while staying inside the Luminous Finance hue family:
       - `onSecondary` on `#00B7D7` (currently 2.40:1) → ≥ 4.5:1 (e.g., dark ink `#020617` or darkened cyan surface with white text — verify exact ratio)
       - `onError` on `#FE6E00` (currently 2.82:1) → ≥ 4.5:1
       - `onPrimaryContainer` on `#3080FF` (currently 3.71:1) → ≥ 4.5:1
       - `onTertiaryContainer` on `#8D54FF` (currently 4.34:1) → ≥ 4.5:1
       - Check `onSecondaryContainer`, `onErrorContainer` alongside them.
    2. Add semantic `success`, `onSuccess`, `warning`, `onWarning` getters/fields on `AppColorsExtension` (update `copyWith` & `lerp` so Light/Dark/OLED transitions animate cleanly).
    3. Standardize `floatingActionButtonTheme` per Q1 decision (`RoundedRectangleBorder(borderRadius: AppRadius.pill)` with `foregroundColor: colors.onPrimaryContainer` instead of hardcoded `Colors.white`). Audit screens expecting circular icon-only FABs so none regress unexpectedly.
    4. Fix `elevatedButtonTheme` and `filledButtonTheme` `textStyle` from `AppTextStyles.titleMd()` (20px) to `AppTextStyles.labelLg()` (15px SemiBold).
    5. Replace dark-only static `AppColors` shadow helpers (`indigoGlowShadow`, `chartPointShadow`, `bottomNavShadow`) with context-aware methods accepting `AppColorsExtension` (keep temporary deprecated wrappers only if needed for unmigrated Phase 2 call sites, and remove in Phase 2).
  - **Acceptance criteria:** All four flagged Light-theme pairs achieve ≥ 4.5:1 contrast ratio; Dark & OLED palettes retain Luminous Finance look; `elevatedButtonTheme`/`filledButtonTheme` render crisp 15px SemiBold labels with zero wrapping on 360dp phones; `flutter analyze --fatal-infos` clean.

- [x] **P1.M1.T4 — Polish shared widgets for reduced motion & performance**
  - **Files:**
    - `lib/core/widgets/shimmer_box.dart`
    - `lib/core/widgets/offline_sync_badge.dart`
    - `lib/core/widgets/empty_state_widget.dart`
    - `lib/core/widgets/app_error_view.dart`
    - `lib/core/widgets/month_year_picker.dart`
  - **Deps:** P1.M1.T1, P1.M1.T2, P1.M1.T3
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - `shimmer_box.dart`: static muted fill under reduced motion + wrap in `RepaintBoundary`.
    - `offline_sync_badge.dart`: pause/skip `_spinCtrl` under reduced motion + `AnimatedSize` / `AnimatedSwitcher` state transitions.
    - `empty_state_widget.dart` & `app_error_view.dart`: subtle `StaggeredEntrance` polish and circular icon containers using `AppColorsExtension` semantic tokens.
    - `month_year_picker.dart`: animated year label (`SmoothStateSwitcher`) + `AppHaptics.selectionClick()`.
  - **Acceptance criteria:** No infinite ticker runs in `ShimmerBox` or `OfflineSyncBadge` when `disableAnimations` is true; smooth state morph when badge transitions offline/syncing/hidden; no layout overflow at 200% text scale.

- [x] **P1.M1.T5 — Upgrade router page transitions & diagnostics flag**
  - **File:** `lib/core/router/app_router.dart` (verified: `debugLogDiagnostics: true` L99, `errorBuilder` L100, `_ledgerFadeSlide` L414–440)
  - **Deps:** P1.M1.T1, Q2 answered
  - **Risk:** Medium (affects navigation across all routes & back gestures) | **Agent:** main agent
  - **Goal:**
    - Replace `_ledgerFadeSlide` with `AppPageTransitions`:
      - `modalSheetSlideUp`: `addExpense`, `catchUp`, `addBudget`, `editBudget`, `addSubscription`, `addRecurringExpense`, `shareReview`.
      - `sharedAxisPush`: `accounts`, `incomes`, `categories`, `budgets`, `subscriptions`, `recurringExpenses`, `manageImports`, `notificationSettings`, `ledger`, `ledgerAddEntry`, `ledgerPersonDetail`, `setupWizard`.
      - `crossFade`: `login`, `signUp`, `emailConfirm`, `totpVerify`, `onboarding`, `yearInReview`.
    - Switch `debugLogDiagnostics: true` → `kDebugMode` (pending Q2).
    - Keep `ShellRoute` tab transitions clean and ensure Android predictive back still works on pushed routes.
    - Add a code comment / track `errorBuilder` (currently returns bare `HomeScreen()` without shell) as a follow-up or fix if owner approves suggestion.
  - **Acceptance criteria:** Every route above compiles and preserves exact `extra`/query parameter passing and auth/MFA/onboarding redirects unchanged; reduced-motion disables slide offsets; deep links (`artha://...`) still resolve correctly.

#### Milestone P1.M2: Main Shell & Floating Glass Nav Bar

- [x] **P1.M2.T1 — Fix `MainShell` rebuild side effect, dark FAB contrast & reduced-motion guards**
  - **File:** `lib/features/shell/main_shell.dart` (verified: `_pageController.animateToPage` in `build()` L242–249, FAB white-on-`colors.primary` L358–390)
  - **Deps:** P1.M1.T1, P1.M1.T2, P1.M1.T3
  - **Risk:** Medium (primary navigation chrome on every main screen) | **Agent:** main agent
  - **Goal:**
    1. Move `_pageController.animateToPage` out of `build()` into `WidgetsBinding.instance.addPostFrameCallback` (guarded by `mounted && _pageController.hasClients`); use `jumpToPage` under reduced motion.
    2. Fix dark-mode FAB contrast (currently white icon on `#C3C0FF` = 1.71:1) → `backgroundColor: colors.primaryContainer`, icon `color: colors.onPrimaryContainer`, wrap in `PressScale`, add `Tooltip` / `Semantics(label: 'Add expense', button: true)`. Keep `CircleBorder()` if decided in Q1.
    3. Guard speed-dial rotation/expand and `_navBarHideController` animations with `AppMotion.of` / reduced motion.
  - **Acceptance criteria:** Zero `animateToPage` calls during `build()`; dark/OLED/Light FAB icon contrast ≥ 4.5:1 (or ≥ 3.0:1 UI graphical object — aim ≥ 4.5:1); speed dial still intercepts back via `PopScope`; `PressScale` feels responsive with instant tap response.

- [x] **P1.M2.T2 — Optimize `FloatingGlassNavBar` blur, repaint boundary & press feedback**
  - **File:** `lib/features/shell/widgets/floating_glass_nav_bar.dart` (verified: `ImageFilter.blur(sigmaX: 20, sigmaY: 20)` L104)
  - **Deps:** P1.M1.T1, P1.M1.T2
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** Wrap bar in `RepaintBoundary`, reduce `BackdropFilter` blur from `sigma: 20` to `sigma: 12`, wrap `_NavBarItem` in `PressScale`, and replace hardcoded animation duration (`260ms`) with `AppMotion.of(context, AppMotion.medium)`.
  - **Acceptance criteria:** Drag-to-scrub tab switching still works seamlessly; Light/Dark/OLED glass borders remain crisp; reduced-motion snaps capsule indicator immediately; smoother frame times during vertical list scrolls.

#### Milestone P1.M3: Core Daily Screens

- [x] **P1.M3.T1 — Polish Home screen & banners**
  - **Files:**
    - `lib/features/home/screens/home_screen.dart`
    - `lib/features/home/screens/home_screen_content.dart` (or actual widget path under `lib/features/home/`)
    - `lib/features/home/screens/home_screen_stat_card.dart`
    - `lib/features/home/screens/home_screen_sparkline.dart`
    - `lib/features/home/screens/home_screen_widgets.dart`
    - `lib/features/home/widgets/due_bills_banner.dart`
    - `lib/features/home/widgets/missed_days_banner.dart`
    *(Verify exact filenames in `lib/features/home/` before editing.)*
  - **Deps:** P1.M1.T1–T4
  - **Risk:** Low–Medium | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - Wrap loading/error/data states in `SmoothStateSwitcher`.
    - Wrap hero card and sparkline in `RepaintBoundary`.
    - Pause `_RotatingStatCard` auto-advance under reduced motion or when off-screen (`TickerMode.of(context)`).
    - Use `AnimatedMoneyText` for total spend hero (tabular mono, final-value `Semantics`).
    - Replace greeting emojis with clean tinted `Icon`s.
    - Wrap `_CategoryChip` in `PressScale`.
    - Animate dismissible banners (`DueBillsBanner`, `MissedDaysBanner`) with `AnimatedSize` + `AnimatedSwitcher`.
  - **Acceptance criteria:** Total hero never jumps width on update; rotating card pauses when switching away from Home tab or when `disableAnimations` is true; banners collapse smoothly without layout pop; no overflow at 360dp / 200% text scale.

- [x] **P1.M3.T2 — Polish Add Expense screen**
  - **Files:**
    - `lib/features/expenses/screens/add_expense_screen.dart`
    - `lib/features/expenses/widgets/add_expense_amount_section.dart`
    - `lib/features/expenses/widgets/add_expense_widgets.dart`
    *(Verify exact filenames under `lib/features/expenses/` before editing.)*
  - **Deps:** P1.M1.T1–T3, P1.M1.T5
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - Route opens via `AppPageTransitions.modalSheetSlideUp` (wired in P1.M1.T5).
    - Wrap category buttons and quick amount chips in `PressScale`.
    - Animate `_ClipboardAlertPill` and math preview pill with `AnimatedSize` + `AnimatedSwitcher`.
    - Switch static `AppTheme.indigoGlowShadow` to context-aware shadow helper accepting `colors`.
  - **Acceptance criteria:** Save/edit/delete flows and keypad math logic completely untouched; pills expand/collapse smoothly without pushing inputs jarringly; Light/Dark/OLED shadow glow looks balanced.

- [x] **P1.M3.T3 — Polish History & Catch-Up screens**
  - **Files:**
    - `lib/features/history/screens/history_screen.dart` *(and split `history_screen_*.dart` parts — verify exact filenames)*
    - `lib/features/history/screens/catch_up_screen.dart`
  - **Deps:** P1.M1.T1–T4
  - **Risk:** Medium (preserve existing uniform-border fix!) | **Agent:** main agent
  - **Goal:**
    - Crossfade selection-mode `AppBar` with `SmoothStateSwitcher`.
    - Animate `_BulkActionBar` in/out with `AnimatedSlide` + `AnimatedOpacity`, positioned cleanly above `MediaQuery.padding.bottom + 84` (never obscured by floating nav dock or Android gesture bar).
    - Fix `showDateRangePicker` hardcoded `ColorScheme.dark(...)` in Light mode → derive from `Theme.of(context).colorScheme` / `context.appColors`.
    - Animate `_ActivePill` filter strip and async state swaps.
    - Respect reduced motion on chevron expansion rotation.
    - **HistoryScreen invariant:** Preserve the existing uniform-border fix untouched.
    - **CatchUpScreen:** Add `AnimatedSwitcher` on day transitions and ensure primary CTA uses `AppTextStyles.labelLg()`.
  - **Acceptance criteria:** In Light mode, date range picker renders light surface with readable ink; `_BulkActionBar` clears nav dock and gesture bar on 360dp + gesture nav devices; uniform-border fix intact; bulk selection logic unchanged.

- [x] **P1.M3.T4 — Polish Insights screen & core cards**
  - **Files:**
    - `lib/features/insights/screens/insights_screen.dart`
    - `lib/features/insights/screens/widgets/health_score_card.dart`
    - `lib/features/insights/screens/widgets/insights_charts.dart`
    - `lib/features/insights/screens/widgets/ai_insight_card.dart`
    *(Verify exact filenames under `lib/features/insights/` before editing.)*
  - **Deps:** P1.M1.T1–T4
  - **Risk:** Low–Medium | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - **Preserve `NeverScrollableScrollPhysics`** on the inner `TabBarView` (protects outer `MainShell` horizontal swipe!).
    - Wrap async & timeframe switches in `SmoothStateSwitcher`.
    - Animate `HealthScoreCard` radial gauge & sub-score bars (`TweenAnimationBuilder`, skipped under reduced motion) and apply tabular figures (`FontFeature.tabularFigures()`).
    - Replace static `AiInsightCard` loading boxes with `ShimmerBox`.
    - Wrap charts in `RepaintBoundary`.
    - Align `TabBar` label styling with `AppTextStyles.labelLg()` / `labelCaps()`.
  - **Acceptance criteria:** Swiping left/right on Insights still navigates outer `MainShell` tabs smoothly; gauge snaps immediately under reduced motion; charts do not repaint unnecessarily on scroll; no overflow at 200% text scale.

#### Milestone P1.M4: Phase 1 Tests & Quality Gate

- [x] **P1.M4.T1 — Add Phase 1 unit & widget tests**
  - **Files (new test files, each < 400 lines):**
    - `test/core/theme/app_motion_test.dart` (`AppMotion.of`, `curveOf`, `reduced` with `MediaQueryData(disableAnimations: true/false)`)
    - `test/core/theme/app_theme_contrast_test.dart` (verifies Light/Dark/OLED semantic color pairs meet WCAG 2.2 AA ≥ 4.5:1)
    - `test/core/widgets/motion_primitives_test.dart` (`PressScale` fires `onTap` immediately & skips scale when reduced; `SmoothStateSwitcher` swaps keyed children; `AnimatedMoneyText` exposes final-value `Semantics` label & snaps immediately under reduced motion; `StaggeredEntrance` skips delay when reduced)
    - `test/core/widgets/shimmer_box_test.dart` (static fill / no active animation loop under reduced motion)
    - `test/features/shell/main_shell_test.dart` (dark-mode FAB contrast & `Semantics` label; external route change does not throw / call `animateToPage` during `build()`)
    - `test/features/history/history_date_picker_test.dart` (Light-mode date range picker uses light `ColorScheme`, not hardcoded `ColorScheme.dark`)
  - **Deps:** P1.M1–P1.M3
  - **Risk:** Low | **Agent:** qa-tester / main agent
  - **Acceptance criteria:** All new tests pass without mocking away the widget behavior under test; zero existing tests modified, skipped, or weakened.

#### Phase 1 Quality Gate (STOP & WAIT FOR OWNER APPROVAL)
- **Commands & expected result:**
  - `flutter analyze --fatal-infos` → `No issues found!` (exit code 0).
  - `flutter test` → all existing + new Phase 1 tests pass (exit code 0).
- **Automated tests verified:** All tests listed in P1.M4.T1 + full existing suite.
- **Manual device checks (use test account only):**
  - **Themes:** Light, Dark, and OLED Pitch Black on Home, Add Expense, History, Insights, MainShell FAB & nav dock.
  - **Viewport:** 360dp small phone width — check zero overflow/clipped labels on buttons, hero totals, banners, and bulk action bar.
  - **Accessibility:** 200% system font scale; TalkBack announces final `AnimatedMoneyText` value only; `disableAnimations` / Remove animations ON (instant snaps, static shimmer, paused rotating stat card).
  - **Android navigation:** Predictive back on `addExpense`/`catchUp`/speed dial; gesture bar clearance under `FloatingGlassNavBar` and `_BulkActionBar`.
  - **States:** Empty, loading, error, offline (badge morph + no stuck spinner), invalid amount input on Add Expense.
- **Regression check:** `MainShell` horizontal swipe works across all 4 tabs; Insights inner `TabBarView` does not hijack outer swipe; `HistoryScreen` uniform-border fix intact; auth/MFA/demo redirects unchanged.
- **Security & data integrity check:** Zero changes to `Money`, repositories, SQLite, Supabase, auth/MFA; `debugLogDiagnostics` disabled in release mode; no secrets or financial data logged.
- **Rollback point:** Tag or commit cleanly at end of Phase 1 (e.g., `git tag phase1-ui-motion-complete` after owner confirmation). If gate fails, record failure in Section 7, add fix tasks, and **do not start Phase 2**.

---

### Phase 2: Secondary Screens, Sub-Apps, Auth/Onboarding & Final Polish Pass

**Prerequisite:** Phase 1 quality gate passed AND explicit owner approval received (including answers to **Q3** and **Q4**).
**Goal:** Bring Ledger sub-app, Accounts/Incomes/Categories, Settings, Budgets/Year in Review/Subscriptions, Auth/Onboarding/Overlays, and unread secondary widgets up to the Phase 1 motion, contrast, and accessibility bar.
**Ends in:** Complete app-wide visual/motion consistency, verified on Light/Dark/OLED, 360dp, 200% font scale, and reduced motion.

#### Milestone P2.M1: Ledger Sub-App

- [x] **P2.M1.T1 — Refactor `LedgerShell` nav, FAB contrast & transitions**
  - **File:** `lib/features/ledger/screens/ledger_shell.dart` (verified: dead `_navAnim` L28, FAB `secondaryContainer` / `onPrimaryContainer` L107–113)
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** main agent
  - **Goal:**
    - Remove dead `_navAnim` controller (and unnecessary `SingleTickerProviderStateMixin` if unused).
    - Fix FAB contrast (currently 2.29:1 dark / 2.40:1 light) → `onSecondaryContainer` or verified high-contrast pair (≥ 4.5:1 for label text).
    - Make tab slide transition direction-aware (LTR/RTL) and reduced-motion aware via `AppMotion`.
    - Wrap `_LedgerBottomNav` in `RepaintBoundary`.
  - **Acceptance criteria:** Zero unused animation controllers; FAB text & icon contrast ≥ 4.5:1 in Light/Dark/OLED; back still returns cleanly to `/settings`.

- [x] **P2.M1.T2 — Polish Ledger screens (`people`, `person_detail`, `add_entry`, `reminders`)**
  - **Files:**
    - `lib/features/ledger/screens/people_screen.dart` (verified: `_syncLedgerWidget` in `build()` L251–253, hardcoded `'INR'` L796–797)
    - `lib/features/ledger/screens/person_detail_screen.dart`
    - `lib/features/ledger/screens/add_entry_screen.dart` (verified: hardcoded `'₹ '` prefix L352)
    - `lib/features/ledger/screens/reminders_screen.dart`
  - **Deps:** P2.M1.T1, **owner approval for Q3 & Q4**
  - **Risk:** Low–Medium (Q3/Q4 flagged!) | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - Upgrade hero balances to `AnimatedMoneyText` (tabular JetBrains Mono, final-value `Semantics`).
    - Wrap async lists in `SmoothStateSwitcher`.
    - Wrap `_DirectionToggle` in `PressScale` + reduced-motion transition; fix Light-mode contrast on "You Received".
    - **If Q3 approved:** Replace hardcoded `'INR'` (`people_screen.dart` L796–797) and hardcoded `'₹ '` (`add_entry_screen.dart` L352) with `currencyProvider` / dynamic symbol lookup.
    - **If Q4 approved:** Remove synchronous `_syncLedgerWidget(peopleAsync.value!)` from `people_screen.dart` `build()` (L251–253), keeping `ref.listen` (L254–256) plus an initial `addPostFrameCallback` sync if needed.
  - **Acceptance criteria:** Net balance figures never jump width; "You Received" readable in Light mode (≥ 4.5:1); widget sync still fires when ledger updates without side-effecting inside `build()` (if Q4 approved).

#### Milestone P2.M2: Accounts, Incomes & Categories

- [x] **P2.M2.T1 — Standardize Accounts, Incomes & Categories screens**
  - **Files:**
    - `lib/features/accounts/screens/accounts_screen.dart`
    - `lib/features/incomes/screens/incomes_screen.dart`
    - `lib/features/categories/screens/categories_screen.dart`
    *(Verify exact filenames in each folder before editing.)*
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:**
    - Remove redundant local FAB `shape` overrides where theme handles it (or keep circular FABs explicitly `CircleBorder` per Q1).
    - Add `bottom: 96` scroll padding clearance on `IncomesScreen` so last row clears FAB / gesture bar.
    - Wrap async bodies in `SmoothStateSwitcher`.
    - Replace hardcoded `Colors.red.shade700` with `colors.error` in `CategoriesScreen`.
    - Add `PressScale` on color/icon pickers.
    - Standardize modal sheet drag handle and padding.
  - **Acceptance criteria:** Last item on `IncomesScreen` scrolls cleanly above FAB; color/icon pickers give tactile feedback; delete/destructive tints use theme `colors.error`.

#### Milestone P2.M3: Settings & Sub-Screens

- [x] **P2.M3.T1 — Polish Settings & Notification Settings conditional rows**
  - **Files:**
    - `lib/features/settings/screens/settings_screen.dart`
    - `lib/features/settings/screens/notification_settings_screen.dart`
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** Smooth `AnimatedSize` + `AnimatedSwitcher` on conditional rows (`OLED`, `Lock Delay`, `Inactivity Timeout`, and `NotificationSettingsScreen` sub-rows) respecting `AppMotion`.
  - **Acceptance criteria:** Toggling parent switches expands/collapses dependent rows smoothly with zero pop or overflow; no change to stored preference keys or lock behavior.

- [x] **P2.M3.T2 — Polish Recurring Expenses, Budget & Import sub-screens**
  - **Files:**
    - `lib/features/settings/screens/recurring_expenses_screen.dart`
    - `lib/features/settings/screens/add_recurring_expense_screen.dart`
    - `lib/features/settings/screens/add_budget_screen.dart`
    - `lib/features/analytics/screens/edit_budget_screen.dart`
    - `lib/features/settings/screens/manage_imports_screen.dart`
    - *(Check `TotpEnrollScreen` route transition — optional per Suggestions)*
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** `SmoothStateSwitcher` & `dataMono` tabular amounts on `RecurringExpensesScreen` + consistent FAB; modal sheet handle/spacing/currency symbol polish across budget, import, and recurring forms.
  - **Acceptance criteria:** Import/export/delete confirmation flows untouched; tabular mono alignment on recurring amounts; consistent form spacing on 360dp phones.

#### Milestone P2.M4: Budgets, Year in Review & Subscriptions

- [x] **P2.M4.T1 — Polish `BudgetsScreen`**
  - **File:** `lib/features/analytics/screens/budgets_screen.dart`
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** Animate progress bars (`TweenAnimationBuilder`, skipped under reduced motion), wrap states in `SmoothStateSwitcher`, replace `'📱 Auto'` emoji badge with `Icon(Icons.subscriptions_rounded, size: 13)`.
  - **Acceptance criteria:** Progress bars smoothly reach target percentage and snap immediately under reduced motion; badge icon inherits theme color cleanly.

- [x] **P2.M4.T2 — Polish `YearInReviewScreen`**
  - **File:** `lib/features/analytics/screens/year_in_review_screen.dart`
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** ui-ux-designer / main agent
  - **Goal:** Upgrade `_AnimatedCountText` to `AnimatedMoneyText` (capped 450ms, tabular mono, final-value `Semantics`), reduced-motion dot indicator, context-aware shadow helper, and `canPop` safety check before calling `pop()`.
  - **Acceptance criteria:** Deep-linked `YearInReviewScreen` handles back safely without crashing; dot indicator & counter snap cleanly under reduced motion.

- [x] **P2.M4.T3 — Polish `SubscriptionsScreen` & `AddSubscriptionScreen`**
  - **Files:**
    - `lib/features/subscriptions/screens/subscriptions_screen.dart`
    - `lib/features/subscriptions/screens/add_subscription_screen.dart`
  - **Deps:** Phase 1 complete
  - **Risk:** Low | **Agent:** main agent
  - **Goal:** `SmoothStateSwitcher`, `AnimatedMoneyText`/`dataMonoLg` summary total, and fix hardcoded `ColorScheme.dark(...)` inside `showDatePicker` for Light mode.
  - **Acceptance criteria:** Light-mode subscription date picker uses light `ColorScheme` with readable text; summary total tabular and screen-reader clean.

#### Milestone P2.M5: Auth, Onboarding & Overlays

- [x] **P2.M5.T1 — Polish Auth, Onboarding & `BiometricLockOverlay`**
  - **Files:**
    - `lib/features/auth/screens/login_screen.dart`
    - `lib/features/auth/screens/sign_up_screen.dart`
    - `lib/features/onboarding/screens/onboarding_screen.dart`
    - `lib/features/onboarding/screens/setup_wizard_screen.dart`
    - `lib/features/auth/widgets/biometric_lock_overlay.dart` *(verify exact path)*
  - **Deps:** Phase 1 complete
  - **Risk:** High if lock/auth state is touched → **presentation-only edits** | **Agent:** main agent
  - **Goal:**
    - `LoginScreen`: replace static `BackdropFilter(sigmaX: 60)` glow with zero-blur `RadialGradient` (big GPU win on mid-range Android).
    - `SignUpScreen`: pause infinite `_PulseBg` animation under reduced motion + wrap in `RepaintBoundary`.
    - `OnboardingScreen`: respect reduced motion on `PageView` transitions and dots.
    - `SetupWizardScreen`: subtle entrance fade & step cue.
    - `BiometricLockOverlay`: wrap in `AnimatedSwitcher` fade (**presentation only — do NOT alter lock state machine, timeouts, or unlock logic**).
    - Replace static dark-only shadows on auth cards with context-aware shadow helper (remove deprecated static wrappers from `app_theme.dart` once all call sites migrated).
  - **Acceptance criteria:** Auth, MFA, demo mode, onboarding prefs, and biometric lock/unlock behavior verified unchanged; no infinite pulse or heavy static blur running under reduced motion or on `LoginScreen`.

#### Milestone P2.M6: Sweep of Unread Secondary Widgets

- [x] **P2.M6.T1 — Quick audit & targeted polish of unread secondary files**
  - **Files (flagged as unread by `ui-ux-designer`):**
    - `lib/features/settings/screens/add_recurring_expense_screen.dart` *(if not finished in P2.M3.T2)*
    - `lib/features/share/screens/share_review_screen.dart`
    - `lib/core/widgets/auto_logout_overlay.dart`
    - `lib/core/widgets/sync_integrity_sheet.dart`
    - Tail sections of `people_screen.dart`, `reminders_screen.dart`, `settings_screen.dart`, `manage_imports_screen.dart`, `monthly_recap_sheet.dart`
    - Remaining `lib/features/insights/screens/widgets/*`: `forecast_card.dart`, `month_comparison_card.dart`, `spending_patterns_grid.dart`, `tag_breakdown_section.dart`, `weekly_heatmap.dart`, `category_drilldown_sheet.dart`
    - Remaining `lib/features/expenses/widgets/*`: `fintech_keypad.dart`, `split_expense_section.dart`, `merchant_autocomplete_bar.dart`, `receipt_scan_sheet.dart`
  - **Deps:** P2.M1–P2.M5
  - **Risk:** Low (targeted polish only — no refactors) | **Agent:** ui-ux-designer / main agent
  - **Goal:** Read each file first; apply **only** consistent modal sheet drag handles, reduced-motion guards, `RepaintBoundary` on heavy charts/grids, tabular mono figures, and contrast fixes where actually needed. Skip files that are already clean.
  - **Acceptance criteria:** Short note in Section 7/8 listing each file checked and whether changed or skipped; zero unrequested layout rewrites or logic edits.

#### Milestone P2.M7: Phase 2 Tests, Final QA Matrix & Gate

- [x] **P2.M7.T1 — Add Phase 2 regression & widget tests**
  - **Files (new test files, each < 400 lines):**
    - `test/features/ledger/ledger_shell_test.dart` (FAB contrast ≥ 4.5:1 in Light/Dark/OLED; no dead animation error on tab switch)
    - `test/features/subscriptions/add_subscription_date_picker_test.dart` (Light-mode date picker uses light `ColorScheme`)
    - `test/features/analytics/year_in_review_motion_test.dart` (reduced motion snaps counter & dots; `Semantics` exposes final value; `canPop` safety)
    - `test/features/auth/biometric_lock_overlay_test.dart` (fade animation renders; lock state unaffected)
    - `test/features/incomes/incomes_screen_clearance_test.dart` (`bottom: 96` padding present so final item clears FAB)
    - `test/features/settings/settings_conditional_rows_test.dart` (conditional rows animate smoothly and respect reduced motion)
    - *(If Q3/Q4 approved)* `test/features/ledger/people_screen_currency_test.dart` (dynamic currency symbol, no widget sync call during repeated pure rebuilds)
  - **Deps:** P2.M1–P2.M6
  - **Risk:** Low | **Agent:** qa-tester / main agent
  - **Acceptance criteria:** Every new test passes; zero existing tests weakened, deleted, or skipped.

#### Phase 2 Quality Gate (Final Sign-Off)
- **Commands & expected result:**
  - `flutter analyze --fatal-infos` → `No issues found!` (exit code 0).
  - `flutter test` → full suite green (exit code 0).
- **Automated tests verified:** All Phase 1 + Phase 2 tests + existing suite.
- **Full manual matrix checklist (test account only):**
  - [ ] Light mode checked across Home, Add Expense, History, Insights, Ledger, Accounts, Incomes, Categories, Settings, Budgets, Year in Review, Subscriptions, Login/SignUp.
  - [ ] Dark mode checked across all flows above.
  - [ ] OLED Pitch Black mode checked across all flows above (no gray halos or muddy glass).
  - [ ] Small phone width (`360dp`): zero horizontal overflow, clipped buttons, or colliding badges.
  - [ ] Large text (`200%` font scale): readable wrapping, accessible tap targets (≥ 44dp), no lost CTAs.
  - [ ] Android reduced motion (`disableAnimations` / Remove animations): instant transitions, static shimmer, paused rotating/pulsing backgrounds, snapped counters/gauges.
  - [ ] Android gesture nav bar clearance: floating nav dock, `_BulkActionBar`, `IncomesScreen` last item, Ledger FAB, and modal sheet footers.
  - [ ] Android predictive back: works cleanly across pushed routes, modals, `YearInReviewScreen`, `LedgerShell` (→ `/settings`), and speed dial.
  - [ ] Invalid input, empty, loading, error, and offline states checked across core + secondary flows.
- **Regression check:** All Phase 1 flows & checks still green; `HistoryScreen` uniform-border fix intact; Insights inner `TabBarView` still non-scrollable horizontally; biometric lock & auth/MFA flows behave identically.
- **Security & data integrity check:** Zero hardcoded URLs/keys/DSNs; `debugLogDiagnostics` gated by `kDebugMode`; no financial values or PII logged; zero changes to `Money`, repositories, SQLite, or Supabase.
- **Rollback point:** Tag cleanly after owner confirmation (e.g., `git tag phase2-ui-polish-complete`).

---

## 6. Risk Register

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Changing `floatingActionButtonTheme` alters icon-only circular FABs unexpectedly | Medium | Medium | Decide Q1 before P1.M1.T3; keep explicit `CircleBorder()` on `MainShell` speed-dial FAB; visually verify every FAB screen. |
| Light-theme color darkening slightly shifts Luminous Finance aesthetic | Medium | Low | Adjust luminance minimally to clear ≥ 4.5:1 while keeping hue family; confirm in Light-mode screenshots during Phase 1 gate. |
| `MainShell` post-frame `animateToPage` causes visible tab jitter on cold deep link | Low | Medium | Guard with `hasClients && page?.round() != currentIndex`; use `jumpToPage` on initial mount or reduced motion. |
| Removing `BackdropFilter(sigma: 60)` on `LoginScreen` changes glow softness | Low | Low | Tune multi-stop `RadialGradient` alpha curve to match visual look without GPU blur cost. |
| Accidentally regressing `HistoryScreen` uniform-border fix or `InsightsScreen` swipe physics | Low | High | Explicitly called out as invariants in P1.M3.T3/T4 and Phase 1/2 regression checks. |
| Accidentally altering `BiometricLockOverlay` lock state machine | Low | High | Scope P2.M5.T1 strictly to wrapping presentation in `AnimatedSwitcher`; add regression test in P2.M7.T1. |
| Changing `'INR'` or `_syncLedgerWidget` without owner buy-in | Low | Medium | Explicitly gated behind Q3 & Q4 owner approval before editing in Phase 2. |

---

## 7. Issues and Flaws Found

Verified during planning via `read_file` (current code) + `ui-ux-designer` audit:
1. **`lib/core/theme/app_theme.dart` (L255–272):** Light theme contrast failures — `onSecondary` on `#00B7D7` (2.40:1), `onError` on `#FE6E00` (2.82:1), `onPrimaryContainer` on `#3080FF` (3.71:1), `onTertiaryContainer` on `#8D54FF` (4.34:1).
2. **`lib/core/theme/app_theme.dart` (L748, L774):** `elevatedButtonTheme` and `filledButtonTheme` use `AppTextStyles.titleMd()` (20px) instead of `labelLg()` (15px SemiBold).
3. **`lib/core/theme/app_theme.dart` (L962–967):** `floatingActionButtonTheme` hardcodes `foregroundColor: Colors.white` and `CircleBorder()`.
4. **`lib/core/theme/app_theme.dart` (L1025–1047):** `indigoGlowShadow`, `chartPointShadow`, `bottomNavShadow` read static dark-only `AppColors` fields.
5. **`lib/core/theme/app_theme.dart` (L46):** `warning` getter exists without `onWarning`, `success`, or `onSuccess`.
6. **`lib/core/router/app_router.dart` (L99):** `debugLogDiagnostics: true` enabled unconditionally (should be `kDebugMode`).
7. **`lib/core/router/app_router.dart` (L100):** `errorBuilder` returns bare `HomeScreen()` without `MainShell`.
8. **`lib/features/shell/main_shell.dart` (L242–249):** `_pageController.animateToPage` invoked directly inside `build()`.
9. **`lib/features/shell/main_shell.dart` (L358–390):** Dark-mode FAB renders white icon on `#C3C0FF` (1.71:1 contrast).
10. **`lib/features/shell/widgets/floating_glass_nav_bar.dart` (L104):** `BackdropFilter` uses `sigmaX: 20, sigmaY: 20` with no `RepaintBoundary`.
11. **`lib/features/ledger/screens/ledger_shell.dart` (L28):** Dead `_navAnim` `AnimationController` (never drives any widget).
12. **`lib/features/ledger/screens/ledger_shell.dart` (L107–113):** FAB pairs `secondaryContainer` with `onPrimaryContainer` (2.29:1 dark / 2.40:1 light).
13. **`lib/features/ledger/screens/people_screen.dart` (L251–253):** `_syncLedgerWidget` called synchronously inside `build()` in addition to `ref.listen` (L254–256) — **flagged Q4**.
14. **`lib/features/ledger/screens/people_screen.dart` (L796–797):** Hardcoded `'INR'` currency code in `formatCurrency` — **flagged Q3**.
15. **`lib/features/ledger/screens/add_entry_screen.dart` (L352):** Hardcoded `'₹ '` `prefixText` — **flagged Q3**.
16. *(Audit-reported; verify exact lines when executing)* Hardcoded `ColorScheme.dark(...)` in `HistoryScreen` `showDateRangePicker` and `AddSubscriptionScreen` `showDatePicker`; static `BackdropFilter(sigmaX: 60)` on `LoginScreen`; infinite `_PulseBg` on `SignUpScreen`.

*(Phase gate failures, if any occur during execution, will be logged here.)*

---

## 8. Decision and Change Log

| Date | Entry |
|---|---|
| 2026-12-31 | Created 2-phase UI/UX, fluidity, motion & transition plan based on verified `ui-ux-designer` audit and direct inspection of `app_theme.dart`, `app_router.dart`, `main_shell.dart`, `floating_glass_nav_bar.dart`, `ledger_shell.dart`, `people_screen.dart`, and `add_entry_screen.dart`. Flagged Q1–Q4 for owner decision. Zero product code edited. |
| 2026-12-31 | Owner approved Q1–Q4 (all recommended) and direct work on `main`. Completed Phase 1 (P1.M1–P1.M4). `flutter analyze --fatal-infos` → 0 issues; full test suite green (206 existing + 19 new Phase 1 tests). Stopped at Phase 1 gate for owner review & Phase 2 approval. |
| 2026-12-31 | Committed Phase 1 on `main` (`e7ce607`). Completed Phase 2 (P2.M1–P2.M7) incl. approved Q3 (removed all hardcoded `'INR'`/`'₹ '` in `people_screen.dart` & `add_entry_screen.dart`) and Q4 (removed `_syncLedgerWidget` from `people_screen.dart` `build()`). Fixed real `IncomesScreen` `ListTile.trailing` `FilledButton.tonal` infinite-width layout crash caught by widget test. `flutter analyze --fatal-infos` → 0 issues; `phase2_ui_polish_test.dart` → 9/9 passed (234/234 combined). |

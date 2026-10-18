# Artha 💸

**Artha** is an ultra-premium, privacy-first personal finance and expense management application built with **Flutter**, **SwiftUI / WidgetKit**, and **Supabase**. It helps you track daily spending, monitor strict budget health with pacing gauges, manage subscriptions, track personal debts with an interactive Ledger, and stay on top of your financial health directly from your Home Screen with 5 native iOS & Android widgets.

Everything is backed by **Supabase** for secure, real-time cloud synchronization with Row-Level Security (RLS), alongside biometric security (Face ID / Touch ID) and 2FA to keep your financial life private and secure.

---

## ✨ Core Features

- **Comprehensive Expense Tracking**: Log expenses quickly with tags, categories, custom dates, and split payments.
- **Dynamic Budget Pulse**: Set overall monthly limits or per-category budgets. Visual gauge meters alert you when pacing too fast.
- **The Personal Ledger**: A built-in split debt tracker. Track exactly who owes you, what you owe, and manage settlements seamlessly.
- **Subscriptions & Recurring Payments**: Automated tracking with renewal notifications and calendar awareness.
- **Spending by Category Analytics**: Deep visual insights, proportional breakdowns, and category progress bars.
- **Native iOS & Android Home Screen Widgets**:
  - **Monthly Spend**: Track current month spending and remaining budget at a glance.
  - **Quick Actions**: 1-tap shortcuts to Add Expense, Split Bill, view Ledger, or open Analytics.
  - **Budget Pulse**: Circular gauge displaying percentage spent, remaining budget, and pace status.
  - **Personal Ledger**: Live net balance, what people owe you, and what you owe.
  - **Spending by Category**: Proportional visual analytics of your top spending categories.
  - *Full compatibility with both Small (square) and Medium (rectangle) widget sizes.*
- **Enterprise-Grade Security**:
  - Biometric App Lock (Face ID / Touch ID / Fingerprint)
  - Two-Factor Authentication (TOTP Authenticator)
  - Auto-Logout inactivity timers
- **Cross-Platform & Offline-Ready**: Fast SQLite local caching with instant cloud synchronization.

---

## 📱 Native iOS Widgets (WidgetKit)

Artha features native SwiftUI widgets built with Apple's modern **WidgetKit** framework:

| Widget | Small (Square) | Medium (Rectangle) |
|---|---|---|
| **Monthly Spend** | Month spend + budget status pill | Large figures + budget pacing breakdown |
| **Quick Actions** | 4 fast shortcuts (Expense, Split, Ledger, Insights) | 3 action pills + spent counter |
| **Budget Pulse** | Circular progress gauge + % used | Gauge meter + budget health status badge |
| **Personal Ledger** | Net debt balance + lend/borrow pills | Net balance + dual receive/owe cards |
| **Category Analytics** | Top category with proportional progress bar | Top category + 3 category progress bars |

Widgets synchronize instantly from the app through an atomic App Group container file pipeline and native timeline reloads.

---

## 🚀 Installation & Running

### Option A: Physical iPhone (iOS 15 - iOS 18+) via Sideloadly

1. **Automated CI Build**: Every push to `main` automatically builds `artha-test.ipa` via GitHub Actions (`.github/workflows/build_ios.yml`).
2. Go to the **Actions** tab in this GitHub repository.
3. Click on the latest workflow run and download the `artha-test-ipa` artifact.
4. Unzip the artifact to get `artha-test.ipa`.
5. Connect your iPhone to your PC, open [Sideloadly](https://sideloadly.io), drag and drop `artha-test.ipa`, enter your Apple ID, and hit **Start**.
6. On your iPhone: Go to **Settings > General > VPN & Device Management**, trust your developer certificate, and open Artha!

### Option B: Physical Android Device (APK)

1. Ensure Flutter SDK is installed and USB Debugging is enabled on your phone.
2. Build the production release APK:
   ```bash
   flutter build apk --release --no-tree-shake-icons
   ```
3. Install to your device:
   ```bash
   flutter install
   ```

---

## 🛠 Tech Stack

- **Frontend**: [Flutter](https://flutter.dev/) (Dart 3.x)
- **iOS Extension**: [SwiftUI & WidgetKit](https://developer.apple.com/widgets/) (Native Swift 5)
- **State Management**: [Riverpod](https://riverpod.dev/)
- **Backend / Database**: [Supabase](https://supabase.com/) (PostgreSQL, Auth, RLS)
- **Routing**: GoRouter
- **Crash Reporting & Telemetry**: Sentry Flutter
- **Security & Crypto**: `local_auth` (Biometrics), `crypto`

---

## 👨‍💻 Author

- **GitHub**: [@devp1866](https://github.com/devp1866)

---
*Built with ❤️ for financial freedom.*

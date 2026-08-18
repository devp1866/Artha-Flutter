# Artha 💸

**Artha** is a beautiful, comprehensive, and privacy-first personal finance and expense management application built entirely in Flutter. It helps you track your daily expenses, monitor strict category budgets, manage subscriptions, and automatically split tabs or track debts with friends using a built-in Ledger system.

Everything is backed by **Supabase** for secure, real-time cloud synchronization, while local layers like biometric locks and 2FA keep your financial data strictly confidential.

---

## ✨ Features

- **Comprehensive Expense Tracking**: Log expenses quickly with tags, categories, custom dates, and receipt attachments.
- **Dynamic Budgeting**: Set overall monthly limits or micro-manage budgets on a per-category basis. Visual warnings alert you when you're pacing too fast.
- **The Ledger**: A built-in debt tracker. Track exactly who owes you money, who you owe, and automatically schedule push notification reminders to settle up.
- **Subscriptions & Recurring Expenses**: Never miss a payment. Set up recurring payments that log themselves and notify you days before they renew.
- **Insights & Analytics**: Visualize your spending habits through gorgeous charts, monthly pacing cards, and a comprehensive Year-in-Review generator.
- **Enterprise-Grade Security**: 
  - **Biometric App Lock**: Require Face ID / Fingerprint to open the app.
  - **Two-Factor Authentication (2FA)**: Authenticator App (TOTP) support.
  - **Auto-Logout**: Configurable inactivity timers.
- **Cross-Device Sync**: Real-time cloud sync powered by Supabase with strict Row-Level Security (RLS) guaranteeing data isolation.
- **Data Liberation**: Export your entire financial history to CSV at any time.

---

## 🚀 How to Install and Run on Your Device

If you have cloned this repository and want to run the highly-optimized production version of the app directly on your physical Android device, follow these instructions:

### Prerequisites
1. Ensure you have the [Flutter SDK](https://docs.flutter.dev/get-started/install) installed.
2. Connect your Android device to your computer via USB cable.
3. Ensure **USB Debugging** is enabled in your phone's Developer Options.

### Step 1: Environment Variables
Create a file named `.env` in the root directory of the project. You will need to supply your own Supabase project credentials.
```env
SUPABASE_URL=https://your-project-id.supabase.co
SUPABASE_ANON_KEY=your-anon-key
SENTRY_DSN=your-sentry-dsn (Optional: leave blank to disable crash reporting)
```

### Step 2: Clean and Fetch Dependencies
Wipe any stale cache and download the required packages:
```bash
flutter clean
flutter pub get
```

### Step 3: Build the Release APK
Artha uses dynamically assigned Material Icons from the database for custom categories. To prevent the Flutter compiler from aggressively deleting these icons to save space, you **must** build the APK with the `--no-tree-shake-icons` flag:
```bash
flutter build apk --release --no-tree-shake-icons
```

### Step 4: Install to Your Phone
Once the build is successfully finished, push the compiled APK directly to your connected device using:
```bash
flutter install
```

*(Note: If you have multiple devices or emulators connected, use `flutter devices` to find your phone's ID, then run `flutter install -d <YOUR_DEVICE_ID>`)*

Once it says "Installed successfully", you can unplug your phone, tap the **Artha** app icon in your app drawer, and take control of your finances!

---

## 🛠 Tech Stack
- **Framework**: [Flutter](https://flutter.dev/) (Dart)
- **State Management**: [Riverpod](https://riverpod.dev/)
- **Backend / Database**: [Supabase](https://supabase.com/) (PostgreSQL, Auth, Storage)
- **Routing**: GoRouter
- **Crash Reporting**: Sentry

---

## 👨‍💻 Author
- **GitHub**: [@devp1866](https://github.com/devp1866)

---
*Built with ❤️ for financial freedom.*

# Pre-Publish Checklist

Before publishing or deploying the final version of the app, ensure the following items are updated:

## 1. Legal Documents
Update the placeholder URLs for the Privacy Policy and Terms of Service.
- **File Location:** `lib/features/auth/screens/sign_up_screen.dart`
- **What to change:**
  - Replace `https://example.com/privacy` with your hosted Privacy Policy URL.
  - Replace `https://example.com/terms` with your hosted Terms of Service URL.

## 2. Support Contact
Update the placeholder support email address in Settings.
- **File Location:** `lib/features/settings/screens/settings_screen.dart`
- **What to change:** Replace `support@example.com` with your actual support email address.

## 3. Supabase Configuration
- Ensure your `SUPABASE_URL` and `SUPABASE_ANON_KEY` in your `.env` file point to your production instance if applicable.
- **Edge Functions:** Deploy any Edge Functions (e.g., `delete-account`) to the production Supabase project and set required secrets like `SUPABASE_SERVICE_ROLE_KEY`.

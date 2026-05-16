# Production-Level Bug & Improvement Plan (Remaining Items)

> This document tracks all **outstanding** work needed before a production release of the Restaurant Coupons app. Items already completed (e.g. hard-coded Supabase keys removal, .gitignore update) are **not** listed here.

## ✅ Recently Fixed (Latest Session)

### Critical Bugs Fixed:
1. **Null Safety in Model Parsing** ✅ FIXED
   - Added explicit null validation for all required fields in `Coupon` and `Restaurant` models
   - Prevents crashes from malformed database data
   - Files: `lib/models/coupon.dart`, `lib/models/restaurant.dart`

2. **Unsafe `.single()` Calls** ✅ FIXED
   - Replaced `.single()` with `.maybeSingle()` in critical methods
   - Added proper null checks and user-friendly error messages
   - Fixed in: `fetchCouponById()`, `updateCoupon()`, `fetchRestaurantById()`, `updateRestaurant()`, `getProfileById()`
   - Files: `lib/services/user/coupon_repository.dart`, `lib/services/user/restaurant_repository.dart`, `lib/services/user/profile_repository.dart`

3. **Division by Zero in Featured Coupons** ✅ FIXED
   - Added zero check before division: `if (coupon.totalLimit != null && coupon.totalLimit! > 0)`
   - Prevents crashes when coupons have `totalLimit = 0`
   - File: `lib/services/user/coupon_repository.dart`

4. **Signup Profile Creation Error Handling** ✅ FIXED
   - Added retry logic with exponential backoff (3 retries)
   - Better handling of duplicate key errors
   - Improved logging for debugging
   - File: `lib/services/shared/supabase_service.dart`

5. **Null Pointer in Restaurant Operating Hours** ✅ FIXED
   - Extracted null values to variables before use
   - Added explicit null checks before accessing `open` and `close` times
   - File: `lib/models/restaurant.dart`

6. **Coupon Date Validation Logic** ✅ FIXED
   - Fixed `isValid` getter to include exact start time
   - Changed from `now.isAfter(startAt)` to `!now.isBefore(startAt)`
   - File: `lib/models/coupon.dart`

## Outstanding Tasks (Prioritised Step-by-Step)

1. Security hygiene — **purge secrets from git history**
   • Remove `passwords.txt`, `google-services.json`, `GoogleService-Info.plist` using `git filter-repo` (or GitHub UI).
   • Force-push and advise collaborators to re-clone.
   • Add a security note in the README.
   **Why needed:** Anyone with access to the repository (including past contributors, CI systems, or if the repo is ever made public) can extract hardcoded API keys and passwords. This allows unauthorized database access, notification spoofing, and potential data breaches. Even if files are deleted in the latest commit, they remain in git history forever.

2. (FIXED) Coupon redemption reliability 
   a) **Create atomic Postgres function** `redeem_coupon_atomic(coupon_id, user_id, method)` that:
      – Checks `total_limit`.
      – Verifies the user has not redeemed before.
      – Inserts redemption and increments usage **in one transaction**.
   b) Update `CouponRepository.redeemCoupon` to call this RPC.
   c) In QR scanner, call `hasRedeemedProvider` before showing the confirmation dialog so users see “Already redeemed”.
   **Why needed:** The current implementation has a race condition: two users can simultaneously read `used_count < total_limit`, both pass the check, and both redeem—exceeding the limit. This causes financial loss for restaurants and breaks trust. Additionally, users can redeem the same coupon multiple times if the duplicate check isn't enforced at the database level.

3. (FIXED) Crash visibility
   • Integrate Sentry or Firebase Crashlytics.
   • Wrap `runApp` with `runZonedGuarded`.
   • Add an `ErrorBoundary` widget to catch UI errors.
   **Why needed:** Without crash reporting, you have no visibility into production issues. Users experience crashes silently, and you can't fix what you can't see. This leads to poor app store ratings, user churn, and makes debugging production issues nearly impossible. Error boundaries prevent the entire app from crashing when a single widget fails.

4. (FIXED) Startup failure UX
   • In `AuthChecker`, if `SupabaseService.isInitialized` is false, show a full-screen “Service Unavailable – Tap to retry” screen instead of letting the app crash later.
   **Why needed:** If Supabase initialization fails (network issue, wrong credentials, service outage), the app currently continues running but crashes later when any screen tries to use `SupabaseService.client`. Users see a confusing crash instead of a clear message with a retry option, leading to uninstall and bad reviews.

5. (FIXED) Silent-failure fixes in repositories
   • Repositories should return `AsyncError` instead of empty lists on network / parsing errors.
   • UI layers display an error message with a retry button.
   **Why needed:** When network requests fail or data parsing errors occur, repositories currently return empty lists silently. Users see blank screens and assume there's no data, when actually the app failed to load. This creates confusion, prevents users from retrying, and makes debugging difficult since errors are swallowed.

6. Platform compliance
   • iOS: remove `NSLocationAlwaysAndWhenInUseUsageDescription` from `Info.plist` (or implement real background location usage).
   • Android: set a final `applicationId` (e.g. `com.yourorg.restaurantcoupons`) and add a release signing config in `build.gradle.kts`.
   **Why needed:** Apple will reject apps that declare background location permissions but don't use them—this is a privacy violation. Android requires a unique application ID (not `com.example.*`) and proper signing for Play Store uploads. Without these fixes, the app cannot be published to either store.

7. (FIXED) Stronger input validation
   • Increase password minimum to **8 characters** and add complexity checks.
   • Replace email regex with an RFC-compliant pattern.
   • In coupon editor, ensure `endDate` > `startDate` and `startDate` is not in the past.
   **Status:** ✅ Date validation implemented in `create_coupon_screen.dart` using `Validators.validateCouponDates()`. UI prevents selecting invalid dates, and validation runs before submission. Password validation and email regex improvements should be verified.
   **Why needed:** Weak passwords lead to account takeovers and data breaches. Invalid email formats cause signup/login failures and support tickets. Invalid coupon dates (end before start, past start dates) create business logic errors, confuse users, and waste restaurant marketing budgets on unusable coupons.

8. (FIXED) Performance & resource management
   • Ensure QR `controller?.dispose()` is called on every exit path.
   • Cancel in-flight async calls in `dispose()` using cancellation tokens.
   **Why needed:** Undisposed camera controllers cause memory leaks, battery drain, and crashes after multiple QR scans. Uncancelled network requests continue running after users navigate away, wasting bandwidth, causing race conditions, and potentially updating UI of disposed widgets (leading to crashes).

9. (FIXED) Terms of Service persistence
   • Save acceptance in the `user_profiles` table with a version column.
   • On login, force a Terms screen if the stored version differs from the current app version.
   **Why needed:** Currently, Terms acceptance is only stored locally in SharedPreferences. Users can clear app data and bypass re-accepting updated terms, creating legal compliance issues. If terms change (e.g., new privacy regulations), users must re-accept, but the app has no way to enforce this without server-side tracking.

10. (FIXED) Observability & monitoring
   • Add structured logging (`logger` package).
   • Integrate Firebase Performance Monitoring or Sentry performance spans for critical flows.
   **Why needed:** Without structured logs and performance monitoring, you can't identify slow operations, bottlenecks, or understand user behavior patterns. This makes optimization guesswork and prevents proactive issue detection. Performance issues (slow coupon loading, laggy search) directly impact user retention and app store ratings.

11. Automated testing
   • Unit tests: validators, repository logic.
   • Integration tests: coupon redemption (happy-path and edge cases).
   • Widget tests: QR scanner lifecycle, error screens, Service-Unavailable screen.
   **Why needed:** Without tests, every code change risks breaking existing functionality. Manual testing is slow, error-prone, and doesn't scale. Automated tests catch regressions immediately, enable confident refactoring, and document expected behavior. Critical flows like coupon redemption must be tested to prevent financial losses.

12. (FIXED) Robust date-time parsing
   • Replace direct `DateTime.parse/tryParse` with a helper that throws on invalid data.
   • Remove silent `?? DateTime.now()` fallbacks that hide bad backend values.
   • Add unit tests for common formats and failure cases.
   **Why needed:** Silent fallbacks to `DateTime.now()` when parsing fails create false data: expired coupons appear valid, redemption timestamps are wrong, analytics show fake spikes, and users see incorrect "Member since" dates. This corrupts business logic, breaks financial calculations, and makes debugging nearly impossible since bad data looks legitimate.

13. App identifiers & signing (mobile release readiness)
   • Android: replace `com.example.restaurantcoupons_app` namespace, package, and labels with your organisation’s final ID (e.g. `com.yourorg.restaurantcoupons`).
   • iOS: set the same bundle identifier in `Runner` target settings and `Info.plist`.
   • Move `google-services.json` / `GoogleService-Info.plist` out of repo; fetch via CI or local script.
   • Add Android *release* `signingConfigs` pointing to the production keystore.
   **Why needed:** `com.example.*` package names are reserved and will be rejected by Play Store. Without proper signing, you can't upload release builds. Hardcoded Firebase configs in the repo expose API keys and prevent environment-specific builds (dev/staging/prod). These are all blockers for production deployment.

14. (FIXED) RPush token lifecycle & privacy
   • `FCMService.deleteToken()` exists but is never called; `SupabaseService.signOut()` only clears search history.
   • After logout or account deletion, the old user’s device token stays registered and continues to receive notifications.
   • Call `FCMService().deleteToken()` during logout/account deletion and ensure the Supabase function deactivates that token.
   **Why needed:** This is a serious privacy violation. After logout, the next user who logs in on the same device will receive the previous user's notifications (coupon alerts, redemption confirmations, etc.). This exposes personal data, violates GDPR/CCPA, and creates confusion. Additionally, analytics become inaccurate as notifications are sent to wrong users.

15. (FIXED) Android manifest FCM service
   • `android/app/src/main/AndroidManifest.xml` registers `com.google.firebase.messaging.FirebaseMessagingService` directly (lines 69-75).
   • That class is abstract; Android will log `InstantiationException` and may drop background notifications.
   • Remove the entry and rely on the Flutter plugin's concrete service, or add a custom subclass if you need bespoke handling.
   **Status:** ✅ Fixed - The abstract FCM service registration has been removed from AndroidManifest.xml. The Flutter Firebase plugin's concrete service is now used automatically.
   **Why needed:** Android cannot instantiate abstract classes. When background push notifications arrive, the system tries to create this service, fails with `InstantiationException`, and may silently drop the notification. Users never receive important alerts (new coupons, expiring offers), leading to poor engagement and support complaints. The Flutter Firebase plugin already provides a working service—the duplicate entry conflicts with it.

16. (FIXED) OAuth callback host per environment
   • The manifest intent-filter hard-codes `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback` (lines 54-56).
   • Switching to another Supabase project (staging/prod) will break OAuth unless you remember to edit the manifest.
   • Use Gradle manifest placeholders (e.g. `${SUPABASE_HOST}`) and matching iOS URL schemes per flavor so each build targets the right domain automatically.
   **Why needed:** OAuth (Google/Apple sign-in) will completely fail in staging or production if you use different Supabase projects, because the deep link URL doesn't match. Users can't log in, leading to 100% sign-in failure rate and app abandonment. Manual manifest edits are error-prone and easy to forget during deployments. Build flavors should automatically configure the correct callback URL per environment.

## Summary of Status

### ✅ Completed (Fixed in Latest Session)
- Null safety in model parsing (Coupon, Restaurant)
- Unsafe `.single()` calls replaced with `.maybeSingle()`
- Division by zero protection in featured coupons
- Signup profile creation with retry logic
- Null pointer fixes in restaurant operating hours
- Coupon date validation logic fix
- Date validation in coupon creation screen
- Android manifest FCM service fix

### ⚠️ Remaining Critical Items
1. **Security hygiene** - Purge secrets from git history (HIGH PRIORITY)
2. **Platform compliance** - iOS location permissions, Android app ID and signing
3. **App identifiers & signing** - Replace `com.example.*` with production IDs
4. **Automated testing** - Unit, integration, and widget tests

### 📋 Medium Priority
- Verify password validation strength (8+ chars, complexity)
- Verify email regex is RFC-compliant
- Check for any remaining `.single()` calls in non-critical paths
- Verify all stream subscriptions are properly cancelled
- Review error handling consistency across repositories

### 📝 Notes
- Most critical production bugs have been addressed
- The app is now more robust and handles edge cases gracefully
- Remaining items are primarily deployment/configuration related
- Testing should be prioritized before production release

> Keep this list updated as each item moves to *in_progress* or *completed*.

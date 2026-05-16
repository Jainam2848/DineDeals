# OAuth Redirect URL Setup Guide

This guide ensures all components are configured correctly to fix the "bad_oauth_callback" and "OAuth state parameter missing" errors.

## 🔗 The Redirect URL

### For Mobile Apps (Android & iOS)

Your app uses this **custom scheme** redirect URL for Google and Apple OAuth:
```
io.supabase.flutter://login-callback
```

**This EXACT URL must be configured in all places below.**

### For Web Apps

Web apps use the HTTPS redirect URL:
```
https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
```

---

## ✅ Step 1: Flutter Code (Already Configured)

The Flutter code uses the custom scheme for mobile apps:

**File:** `lib/services/shared/supabase_service.dart`
- Method: `signInWithGoogle()` and `signInWithApple()`
- Mobile: Uses `io.supabase.flutter://login-callback` (custom scheme)
- Web: Uses current origin
- **Status:** ✅ Already correct

**To verify:** Run your app and check console logs when triggering Google/Apple Sign-In:
```
📱 Redirect URL: io.supabase.flutter://login-callback
```

---

## ✅ Step 2: Google Cloud Console

### 2a. Add Authorized Redirect URI

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select your project
3. Navigate to **APIs & Services** → **Credentials**
4. Open your **Web Application** OAuth Client
5. Under **"Authorized redirect URIs"**, click **"+ Add URI"**
6. Add this EXACT URL for **mobile apps**:
   ```
   io.supabase.flutter://login-callback
   ```
   **Note:** For web apps, also add:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```
7. Click **"Save"**

### 2b. Add Authorized JavaScript Origins

1. In the same OAuth Client settings
2. Under **"Authorized JavaScript origins"**, click **"+ Add URI"**
3. Add:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co
   ```
   (Note: Base domain only, no `/auth/v1/callback` path)
4. Click **"Save"**

### 2c. Add SHA-1 Fingerprint (For Android)

1. In the same OAuth Client settings
2. Under **"SHA-1 certificate fingerprints"**, click **"+ Add fingerprint"**
3. Add your Android app's SHA-1:
   ```
   3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
   ```
4. Click **"Save"**

---

## ✅ Step 3: AndroidManifest.xml (Already Configured)

**File:** `android/app/src/main/AndroidManifest.xml`

The intent-filter for custom scheme is already configured correctly:

```xml
<!-- Custom scheme deep link for OAuth callbacks -->
<intent-filter>
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data
        android:scheme="io.supabase.flutter"
        android:host="login-callback" />
</intent-filter>
```

**Status:** ✅ Already correct

**Note:** There's also an HTTPS deep link intent-filter as a fallback, but the primary method uses the custom scheme.

---

## ✅ Step 4: Supabase Dashboard

### 4a. Add Redirect URL

1. Go to [Supabase Dashboard](https://supabase.com/dashboard)
2. Select your project: `ayniilyupwdstfsxdbbn`
3. Navigate to **Authentication** → **URL Configuration**
4. Under **"Redirect URLs"**, add **both** URLs:

   **For mobile apps (REQUIRED):**
   ```
   io.supabase.flutter://login-callback
   ```
   
   **For web apps (if needed):**
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```

**If missing or different:**
1. Click **"+ Add URL"** (or edit existing)
2. **Type manually** (don't copy-paste) the custom scheme URL:
   ```
   io.supabase.flutter://login-callback
   ```
3. **Important:**
   - No trailing slash
   - Exact match required (case-sensitive)
   - This is the primary redirect URL for mobile apps
4. Click **"Save changes"**
5. **Wait 1-2 minutes** for changes to propagate

### 4b. Verify Site URL

1. In Supabase Dashboard, go to **Settings** → **General**
2. Find **"Site URL"** field
3. It **must** be:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co
   ```
   - NOT `http://localhost:3000`
   - NOT the callback URL
   - Just the base domain (no trailing slash)

**If wrong:**
1. Change to: `https://ayniilyupwdstfsxdbbn.supabase.co`
2. Click **"Save"**

### 4c. Verify Google Provider

1. Go to **Authentication** → **Providers** → **Google**
2. Ensure:
   - **Enabled**: ON
   - **Client ID (for OAuth)**: Your Web Application Client ID from Google Cloud Console
   - **Client Secret (for OAuth)**: Your Web Application Client Secret
3. Click **"Save"**

---

## 🔍 Verification Checklist

After completing all steps, verify:

- [ ] **Flutter Code:** Console shows: `📱 Redirect URL: io.supabase.flutter://login-callback`
- [ ] **Google Cloud Console:** Redirect URI added: `io.supabase.flutter://login-callback`
- [ ] **Google Cloud Console:** JavaScript origin added: `https://ayniilyupwdstfsxdbbn.supabase.co` (for web)
- [ ] **Google Cloud Console:** SHA-1 fingerprint added (for Android)
- [ ] **Supabase Dashboard:** Redirect URL added: `io.supabase.flutter://login-callback`
- [ ] **Supabase Dashboard:** Site URL is: `https://ayniilyupwdstfsxdbbn.supabase.co`
- [ ] **Supabase Dashboard:** Google provider is enabled with correct credentials
- [ ] **AndroidManifest.xml:** Intent filter has `io.supabase.flutter://login-callback` scheme
- [ ] **Info.plist (iOS):** `CFBundleURLSchemes` includes `io.supabase.flutter`

---

## 🧪 Testing

1. **Rebuild your app:**
   ```bash
   flutter clean
   flutter pub get
   flutter run
   ```

2. **Trigger Google Sign-In:**
   - Tap "Continue with Google" button
   - Check console logs for the redirect URL

3. **Expected Flow:**
   - Browser opens with Google OAuth
   - User authenticates
   - Google redirects to: `io.supabase.flutter://login-callback?code=...`
   - App deep link handler captures the URL
   - Supabase SDK processes the callback
   - User is signed in successfully

4. **If you see errors:**
   - Check console logs for the exact redirect URL
   - Compare it character-by-character with all three configurations
   - Ensure no trailing slashes, spaces, or typos

---

## 🐛 Common Issues

### Issue: "bad_oauth_callback" error
**Cause:** Redirect URL mismatch between Flutter, Google Cloud Console, or Supabase
**Fix:** Ensure all three places have the EXACT same URL

### Issue: "OAuth state parameter missing"
**Cause:** Supabase is redirecting to base URL (`/`) instead of callback URL
**Fix:** Verify Supabase Redirect URLs includes the full callback path

### Issue: Deep link not opening app
**Cause:** AndroidManifest intent-filter not matching the redirect URL
**Fix:** Verify `android:pathPrefix="/auth/v1/callback"` matches the redirect URL path

### Issue: "requested path is invalid"
**Cause:** Supabase Site URL is wrong or redirect URL not in allowed list
**Fix:** Set Site URL to base domain and add redirect URL to allowed list

---

## 📝 Summary

The redirect URL `io.supabase.flutter://login-callback` must match in **all places**:

1. ✅ **Flutter Code** - Already configured (uses custom scheme for mobile)
2. ⚠️ **Google Cloud Console** - You must add `io.supabase.flutter://login-callback` manually
3. ✅ **AndroidManifest.xml** - Already configured with custom scheme
4. ✅ **Info.plist (iOS)** - Already configured with custom scheme
5. ⚠️ **Supabase Dashboard** - You must add `io.supabase.flutter://login-callback` manually

**Important:** For mobile apps (Flutter, Android, iOS), always use the custom scheme:
- ✅ `io.supabase.flutter://login-callback` (for mobile)
- ❌ `https://.../auth/v1/callback` (for web only)

Once all places match, the OAuth flow will work correctly!


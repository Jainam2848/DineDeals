# Google Sign-In OAuth Error Debugging Guide

## Current Error
```
https://ayniilyupwdstfsxdbbn.supabase.co/?error=invalid_request&error_code=bad_oauth_cal
{"error":"requested path is invalid"}
```

## What This Error Means
The `bad_oauth_cal` (bad_oauth_callback) error indicates that Supabase is rejecting the OAuth redirect URL. This happens when:
1. The redirect URL doesn't match what's configured in Supabase
2. The SHA-1 fingerprint isn't added to Google Cloud Console
3. The redirect URI isn't configured in Google Cloud Console

## Your App Configuration

### Expected Redirect URL (Mobile Apps)
Based on your code, your app should be sending:
```
io.supabase.flutter://login-callback
```

**Note:** This is the custom scheme URL used for mobile apps (Android & iOS). For web apps, it uses HTTPS URLs.

### Your SHA-1 Fingerprint
```
3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
```

## Step-by-Step Fix

### Step 1: Verify Supabase Redirect URL Configuration

1. Go to [Supabase Dashboard](https://supabase.com/dashboard)
2. Select your project: `ayniilyupwdstfsxdbbn`
3. Navigate to: **Authentication** → **URL Configuration**
4. Scroll to **"Redirect URLs"** section
5. **Check if this URL exists (for mobile apps):**
   ```
   io.supabase.flutter://login-callback
   ```

**If it's missing or different:**
1. Click **"+ Add URL"** (or edit existing)
2. **Type manually** (don't copy-paste):
   ```
   io.supabase.flutter://login-callback
   ```
   **Note:** This is the custom scheme URL for mobile apps. For web apps, you may also need the HTTPS URL.
3. **Important:** 
   - No trailing slash
   - Must be `https://` (not `http://`)
   - Exact match required
4. Click **"Save changes"**
5. **Wait 1-2 minutes** for changes to propagate

### Step 2: Verify Supabase Site URL

1. In Supabase Dashboard, go to: **Settings** → **General**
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
3. Wait 1-2 minutes

### Step 3: Verify Google Cloud Console Configuration

1. Go to [Google Cloud Console](https://console.cloud.google.com)
2. Select your project
3. Navigate to: **APIs & Services** → **Credentials**
4. Open your **Web Application** OAuth Client (NOT Android client)

#### 3a. Check Authorized Redirect URIs

**Must contain:**
```
https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
```

**If missing:**
1. Click **"+ Add URI"**
2. Add: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
3. Click **"Save"**
4. Wait 2-5 minutes for changes to propagate

#### 3b. Check Authorized JavaScript Origins

**Must contain:**
```
https://ayniilyupwdstfsxdbbn.supabase.co
```

**If missing:**
1. Click **"+ Add URI"**
2. Add: `https://ayniilyupwdstfsxdbbn.supabase.co`
3. Click **"Save"**

#### 3c. Add SHA-1 Fingerprint (CRITICAL)

1. In the same OAuth Client, scroll to **"SHA certificate fingerprints"**
2. Click **"+ Add fingerprint"**
3. Add your SHA-1:
   ```
   3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
   ```
   (You can also use without colons: `3FB52E89B9CF414158C37A46A0C722F64A9CB2BA`)
4. Click **"Save"**
5. Wait 2-5 minutes

### Step 4: Verify Supabase Google Provider

1. In Supabase Dashboard: **Authentication** → **Providers** → **Google**
2. Ensure:
   - ✅ **Enabled**: ON
   - ✅ **Client ID (for OAuth)**: Your **Web Application** Client ID from Google Cloud Console
   - ✅ **Client Secret (for OAuth)**: Your **Web Application** Client Secret
3. Click **"Save"**

**Important:** Use the **Web Application** credentials, NOT Android credentials.

### Step 5: Verify .env File

1. Check your `.env` file in the project root
2. Ensure `SUPABASE_URL` is:
   ```
   SUPABASE_URL=https://ayniilyupwdstfsxdbbn.supabase.co
   ```
   - ✅ Starts with `https://`
   - ✅ No trailing slash
   - ✅ No quotes
   - ✅ No spaces

3. If you changed it, **rebuild** your app:
   ```bash
   flutter clean
   flutter run
   ```

### Step 6: Test the Configuration

1. **Rebuild your app** after any changes:
   ```bash
   flutter clean
   flutter run
   ```

2. **Trigger Google Sign-In** in your app

3. **Check the console logs** for:
   ```
   🔗 Redirect URL: https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```

4. **Copy this exact URL** and verify it matches:
   - Supabase Redirect URLs
   - Google Cloud Console Authorized Redirect URIs

## Common Issues Checklist

- [ ] Redirect URL in Supabase matches exactly: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
- [ ] Site URL in Supabase is: `https://ayniilyupwdstfsxdbbn.supabase.co` (base domain only)
- [ ] Google Cloud Console has redirect URI: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
- [ ] Google Cloud Console has JavaScript origin: `https://ayniilyupwdstfsxdbbn.supabase.co`
- [ ] SHA-1 fingerprint is added to Google Cloud Console: `3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA`
- [ ] Supabase Google provider uses **Web Application** credentials (not Android)
- [ ] .env file has correct `SUPABASE_URL` format
- [ ] App was rebuilt after any .env changes

## Still Not Working?

1. **Wait 5-10 minutes** after making changes (propagation delay)
2. **Clear app data** and try again
3. **Check console logs** for the exact redirect URL being sent
4. **Verify** character-by-character that URLs match (no hidden spaces, exact case)

## Need More Help?

Check the console logs when triggering Google Sign-In. Look for:
- `🔗 Redirect URL: ...` - This is what your app is sending
- Compare this EXACTLY with what's in Supabase and Google Cloud Console


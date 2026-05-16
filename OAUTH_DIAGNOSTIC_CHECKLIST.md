# OAuth Diagnostic Checklist - Step by Step

## Current Error Analysis
**Error:** `https://ayniilyupwdstfsxdbbn.supabase.co/?error=invalid_request&error_code=bad_oauth_call&error_description=OAuth+state+parameter+missing`

**What this means:**
- Supabase is redirecting to the **base URL** (`/`) instead of the callback URL (`/auth/v1/callback`)
- This happens when Supabase **rejects** the redirect URL you sent
- Supabase falls back to the Site URL, which loses the OAuth state

## Root Cause
The redirect URL in your app **does not match** what's configured in Supabase Redirect URLs.

---

## Step 1: Get the Exact Redirect URL from Your App

1. **Run your app** in debug mode (on mobile device/emulator)
2. **Trigger Google Sign-In**
3. **Check the console logs** for this line:
   ```
   📱 Redirect URL: io.supabase.flutter://login-callback
   ```
4. **Copy this EXACT URL**

**Expected format (for mobile apps):**
```
io.supabase.flutter://login-callback
```

**Note:** Mobile apps use the custom scheme URL. Web apps use HTTPS URLs.

---

## Step 2: Verify Supabase Redirect URLs

1. Go to **Supabase Dashboard**: https://supabase.com/dashboard
2. Select your project: `ayniilyupwdstfsxdbbn`
3. Go to **Authentication** → **URL Configuration**
4. Scroll to **"Redirect URLs"** section
5. **Check what's listed there**

### What Should Be There (for mobile apps):
```
io.supabase.flutter://login-callback
```

### Common Issues:
- ❌ Missing the custom scheme URL
- ❌ Has trailing slash: `io.supabase.flutter://login-callback/`
- ❌ Wrong scheme: `https://...` instead of `io.supabase.flutter://`
- ❌ Wrong host: `login-callback` must be exact
- ❌ Has extra spaces or characters
- ❌ URL is completely different

### If It Doesn't Match:
1. **Remove** the existing redirect URL entry
2. Click **"Save changes"**
3. Wait **30 seconds**
4. Click **"+ Add URL"**
5. **Type manually** (don't copy-paste): `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
6. Click **"Save changes"**
7. **Wait 1-2 minutes** for changes to propagate

---

## Step 3: Verify Supabase Site URL

1. Go to **Settings** → **General**
2. Find **"Site URL"** field
3. It should be:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co
   ```

### Common Mistakes:
- ❌ `http://localhost:3000` (WRONG - this causes fallback to wrong URL)
- ❌ `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback` (WRONG - should be base domain only)
- ❌ Has trailing slash

### If Wrong:
1. Change to: `https://ayniilyupwdstfsxdbbn.supabase.co`
2. Click **"Save"**
3. Wait 1-2 minutes

---

## Step 4: Verify Google Cloud Console

1. Go to **Google Cloud Console**: https://console.cloud.google.com
2. **APIs & Services** → **Credentials**
3. Open your **Web Application** OAuth Client (not Android)
4. Check **"Authorized redirect URIs"**

### Must Contain:
```
https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
```

### Also Check:
- **Authorized JavaScript origins** should have:
  ```
  https://ayniilyupwdstfsxdbbn.supabase.co
  ```

### If Missing:
1. Click **"+ Add URI"**
2. Add: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
3. Click **"Save"**
4. Wait 2-5 minutes

---

## Step 5: Verify Supabase Google Provider

1. Go to **Authentication** → **Providers** → **Google**
2. Check:
   - ✅ **Enabled**: ON
   - ✅ **Client ID (for OAuth)**: Your **Web Application** Client ID (not Android)
   - ✅ **Client Secret (for OAuth)**: Your **Web Application** Client Secret
3. Click **"Save"**

---

## Step 6: Verify .env File

1. Open your `.env` file in the project root
2. Check `SUPABASE_URL`:
   ```
   SUPABASE_URL=https://ayniilyupwdstfsxdbbn.supabase.co
   ```

### Must Be:
- ✅ Starts with `https://`
- ✅ No trailing slash
- ✅ No quotes around it
- ✅ No spaces

### If Wrong:
1. Fix the `.env` file
2. **Rebuild** your app: `flutter clean && flutter run`

---

## Step 7: Test After All Changes

1. **Wait 2-3 minutes** after making Supabase changes
2. **Rebuild your app:**
   ```bash
   flutter clean
   flutter run
   ```
3. **Clear browser cache** in the emulator:
   - Open browser settings
   - Clear cache and cookies
4. **Uninstall and reinstall** the app on the emulator
5. **Try Google Sign-In again**

---

## Step 8: Check App Logs Again

After triggering Google Sign-In, check logs for:

```
📱 Redirect URL: io.supabase.flutter://login-callback
```

**Compare this EXACTLY** with what's in Supabase Redirect URLs.

---

## Step 9: Check Supabase API Logs

1. Go to **Supabase Dashboard** → **Logs** → **API Logs**
2. Filter for **authentication** requests
3. Look for the OAuth request
4. Check what **redirect URL** Supabase actually received

This will show if there's a mismatch between what you're sending and what Supabase expects.

---

## Quick Verification Checklist

Before testing, verify:

- [ ] App logs show: `io.supabase.flutter://login-callback` (for mobile)
- [ ] Supabase Redirect URLs contains: `io.supabase.flutter://login-callback` (for mobile)
- [ ] Supabase Site URL: `https://ayniilyupwdstfsxdbbn.supabase.co` (base domain only)
- [ ] Google Cloud Console has the callback URL in Authorized redirect URIs
- [ ] Google Provider in Supabase uses Web Application Client ID/Secret
- [ ] .env file has correct SUPABASE_URL format
- [ ] Waited 2-3 minutes after saving changes
- [ ] Rebuilt app after .env changes
- [ ] Cleared browser cache
- [ ] Uninstalled/reinstalled app

---

## If Still Not Working

1. **Double-check character-by-character:**
   - Copy the URL from app logs
   - Copy the URL from Supabase Redirect URLs
   - Compare in a text editor (check for hidden spaces, special characters)

2. **Try removing and re-adding:**
   - Remove redirect URL from Supabase
   - Save
   - Wait 1 minute
   - Add it again manually
   - Save
   - Wait 2 minutes

3. **Contact Support:**
   - Supabase Support with project reference: `ayniilyupwdstfsxdbbn`
   - Include screenshots of:
     - Your app logs showing the redirect URL
     - Supabase Redirect URLs configuration
     - Google Cloud Console Authorized redirect URIs

---

## Expected Success Flow

When working correctly:
1. App sends: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
2. Google OAuth completes
3. Supabase processes callback
4. Supabase redirects to: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback?code=...&state=...`
5. Android deep link catches it
6. App opens automatically
7. Supabase processes OAuth
8. User is signed in ✅


# OAuth Troubleshooting Guide

## Current Error
`{"error":"requested path is invalid"}` with `error_code=bad_oauth_call`

This error means Supabase is rejecting the OAuth request before processing it.

## Step-by-Step Diagnostic

### 1. Check App Logs
When you trigger Google Sign-In on mobile, check the console logs for:
```
📱 Redirect URL: io.supabase.flutter://login-callback
```

**Copy this EXACT URL** - we'll compare it with Supabase configuration.

### 2. Verify Supabase Redirect URLs (CRITICAL)

1. Go to **Supabase Dashboard** → **Authentication** → **URL Configuration**
2. Under **"Redirect URLs"**, you should see (for mobile apps):
   ```
   io.supabase.flutter://login-callback
   ```

3. **Character-by-character comparison:**
   - Compare the URL from your logs with what's in Supabase
   - Check for:
     - Hidden spaces (copy both and compare in a text editor)
     - Trailing slashes
     - `http://` vs `https://`
     - Extra characters

4. **If it doesn't match exactly:**
   - Remove the redirect URL entry
   - Click "Save changes"
   - Wait 30 seconds
   - Type it manually (don't copy-paste): `io.supabase.flutter://login-callback`
   - Click "Save changes"
   - Wait 1-2 minutes

### 3. Verify Site URL

1. Go to **Settings** → **General**
2. **Site URL** must be:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co
   ```
   - NOT `http://localhost:3000`
   - NOT the callback URL
   - Just the base domain

### 4. Verify Google Provider Configuration

1. Go to **Authentication** → **Providers** → **Google**
2. Ensure:
   - **Enabled**: ON
   - **Client ID (for OAuth)**: Your Web Application Client ID from Google Cloud Console
   - **Client Secret (for OAuth)**: Your Web Application Client Secret
3. Click **"Save"**

### 5. Verify Google Cloud Console

1. Go to **Google Cloud Console** → **APIs & Services** → **Credentials**
2. Open your **Web Application** OAuth Client
3. **Authorized redirect URIs** must contain:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```

### 6. Check Your .env File

Make sure your `.env` file has:
```
SUPABASE_URL=https://ayniilyupwdstfsxdbbn.supabase.co
```
- No trailing slash
- Must start with `https://`
- No quotes around it

### 7. Test After Changes

1. **Wait 1-2 minutes** after saving Supabase changes
2. **Rebuild your app:**
   ```bash
   flutter clean
   flutter run
   ```
3. **Clear browser cache** in the emulator
4. Try Google Sign-In again

## Common Issues

### Issue 1: URL Mismatch
**Symptom:** Redirect goes to base URL with error
**Solution:** Ensure redirect URL in logs matches Supabase Redirect URLs exactly

### Issue 2: Site URL Wrong
**Symptom:** Supabase uses Site URL as fallback
**Solution:** Set Site URL to base domain only (not localhost or callback URL)

### Issue 3: Timing
**Symptom:** Changes don't take effect
**Solution:** Wait 1-2 minutes after saving changes in Supabase

### Issue 4: Cached Configuration
**Symptom:** Old redirect URL still being used
**Solution:** Clear browser cache, rebuild app, uninstall/reinstall

## Expected Flow

1. App sends: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
2. Google OAuth completes
3. Supabase processes callback
4. Supabase redirects to: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback?code=...&state=...`
5. Android deep link catches it
6. App opens and processes OAuth
7. User is signed in

## If Still Not Working

1. **Check Supabase API Logs:**
   - Go to **Supabase Dashboard** → **Logs** → **API Logs**
   - Filter for authentication requests
   - See what redirect URL Supabase actually received

2. **Contact Supabase Support:**
   - Project reference: `ayniilyupwdstfsxdbbn`
   - Error: "requested path is invalid" / "bad_oauth_call"
   - Redirect URL you're sending
   - Screenshots of your configuration

## Quick Verification Checklist

- [ ] Redirect URL in logs: `https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback`
- [ ] Supabase Redirect URLs contains the same URL exactly
- [ ] Site URL: `https://ayniilyupwdstfsxdbbn.supabase.co` (base domain only)
- [ ] Google Cloud Console has the callback URL in Authorized redirect URIs
- [ ] Google Provider enabled in Supabase with correct Client ID/Secret
- [ ] .env file has correct SUPABASE_URL format
- [ ] Waited 1-2 minutes after saving changes
- [ ] Rebuilt app after changes
- [ ] Cleared browser cache


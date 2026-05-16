# Google Sign-In Setup Complete ✅

Google Sign-In has been successfully integrated into your app! This guide will help you complete the configuration.

## ✅ What's Been Implemented

1. **Google Sign-In Method** - Added `signInWithGoogle()` to `SupabaseService`
2. **Login Screen** - Added "Continue with Google" button
3. **Signup Screen** - Added "Continue with Google" button
4. **Deep Link Handling** - Already configured for OAuth callbacks
5. **Android Configuration** - Deep link intent filters are set up

## 🔧 Required Configuration Steps

### Step 1: Configure Supabase Dashboard

1. Go to your [Supabase Dashboard](https://app.supabase.com/)
2. Select your project
3. Navigate to **Authentication** → **Providers**
4. Find **"Google"** and click to expand
5. **Enable Google provider:** Toggle ON
6. **Client ID (for OAuth):** Enter your Web Application Client ID from Google Cloud Console
7. **Client Secret (for OAuth):** Enter your Web Application Client Secret
8. Click **"Save"**

### Step 2: Configure Supabase Redirect URLs

1. In Supabase Dashboard, go to **Authentication** → **URL Configuration**
2. Under **"Redirect URLs"**, ensure this URL is added:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```
   (Replace `ayniilyupwdstfsxdbbn` with your actual Supabase project reference if different)

3. If it's not there, click **"+ Add URL"** and add it
4. Click **"Save changes"**

### Step 3: Configure Google Cloud Console

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Select your project
3. Navigate to **APIs & Services** → **Credentials**
4. Open your **Web Application** OAuth Client

#### 3a. Add Authorized Redirect URIs

1. Under **"Authorized redirect URIs"**, click **"+ Add URI"**
2. Add:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
   ```
   (Replace with your actual Supabase project reference)
3. Click **"Save"**

#### 3b. Add Authorized JavaScript Origins

1. Under **"Authorized JavaScript origins"**, click **"+ Add URI"**
2. Add:
   ```
   https://ayniilyupwdstfsxdbbn.supabase.co
   ```
   (Base domain only, no trailing slash)
3. Click **"Save"**

#### 3c. Add SHA-1 Fingerprint (For Android)

1. In the same OAuth Client, scroll to **"SHA certificate fingerprints"**
2. Click **"+ Add fingerprint"**
3. Add your debug SHA-1:
   ```
   3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
   ```
   (You can also add without colons: `3FB52E89B9CF414158C37A46A0C722F64A9CB2BA`)
4. Click **"Save"**

**To get your SHA-1 fingerprint:**
```bash
# Windows
keytool -list -v -alias androiddebugkey -keystore "%USERPROFILE%\.android\debug.keystore" -storepass android -keypass android

# Mac/Linux
keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android
```

### Step 4: (Optional) Add Google Logo Asset

The app will work without the logo (it uses a fallback icon), but for a better UI:

1. Download the Google logo from [Google Brand Resource Center](https://about.google/brand-resource-center/)
2. Save it as `assets/icons/google_logo.png`
3. The app will automatically use it

## 🧪 Testing

1. **Rebuild your app:**
   ```bash
   flutter clean
   flutter run
   ```

2. **Test Google Sign-In:**
   - Open the app
   - Go to Login or Signup screen
   - Tap "Continue with Google"
   - Select a Google account
   - Grant permissions
   - You should be redirected back to the app and logged in

3. **Verify in Supabase:**
   - Go to Supabase Dashboard → Authentication → Users
   - You should see the new user created

## 🐛 Troubleshooting

### Issue: "redirect_uri_mismatch" Error

**Solution:**
- Verify the redirect URL in Google Cloud Console matches exactly: `io.supabase.flutter://login-callback` (for mobile)
- Verify the redirect URL in Supabase Dashboard matches exactly: `io.supabase.flutter://login-callback` (for mobile)
- Wait 2-5 minutes after making changes (propagation delay)

### Issue: "bad_oauth_cal" Error

**Solution:**
- Check Supabase Redirect URLs configuration
- Verify Site URL in Supabase is set to: `https://ayniilyupwdstfsxdbbn.supabase.co` (base domain only)
- Ensure Google provider is enabled in Supabase

### Issue: Sign-In Opens Browser But Doesn't Return

**Solution:**
- Verify deep link intent filter in AndroidManifest.xml (already configured)
- Check that the redirect URL is correctly added to Supabase
- Clear app data and try again

### Issue: "Developer Error" on Android

**Solution:**
- Verify SHA-1 fingerprint is added to Google Cloud Console
- Ensure package name matches: `com.example.restaurantcoupons_app`
- Rebuild the app after adding SHA-1

## 📝 Important Notes

1. **Use Web Application Credentials**: In Supabase, use the **Web Application** Client ID and Secret, NOT the Android client ID.

2. **Redirect URL Must Match Exactly**: The redirect URL must match character-for-character in both Supabase and Google Cloud Console.

3. **Propagation Delay**: After making changes in Google Cloud Console or Supabase, wait 2-5 minutes for changes to propagate.

4. **User Profile Creation**: When a user signs in with Google for the first time, Supabase will automatically create a user profile. The app's database triggers will handle profile creation.

## ✅ Checklist

- [ ] Google provider enabled in Supabase Dashboard
- [ ] Web Application Client ID and Secret added to Supabase
- [ ] Redirect URL added to Supabase: `https://[project-ref].supabase.co/auth/v1/callback`
- [ ] Redirect URI added to Google Cloud Console: `https://[project-ref].supabase.co/auth/v1/callback`
- [ ] JavaScript origin added to Google Cloud Console: `https://[project-ref].supabase.co`
- [ ] SHA-1 fingerprint added to Google Cloud Console (for Android)
- [ ] App rebuilt after configuration
- [ ] Google Sign-In tested successfully
- [ ] User appears in Supabase Users table after sign-in

## 🎉 You're All Set!

Google Sign-In is now fully integrated. Users can sign in with their Google accounts on both login and signup screens.

For any issues, refer to the troubleshooting section above or check the console logs for detailed error messages.


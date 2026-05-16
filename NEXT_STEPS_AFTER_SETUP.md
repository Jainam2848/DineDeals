# Next Steps After Google Cloud Console & Supabase Setup ✅

After completing the Google Cloud Console and Supabase configuration, follow these steps to test and verify Google Sign-In:

## 🚀 Step 1: Rebuild Your App

After making configuration changes, you need to rebuild your app:

```bash
# From your project root directory
flutter clean
flutter pub get
flutter run
```

**Why rebuild?**
- Ensures all configuration changes are picked up
- Clears any cached configurations
- Applies the latest deep link configurations

---

## 🧪 Step 2: Test Google Sign-In

### On Login Screen:
1. **Open your app**
2. **Navigate to the Login screen**
3. **Tap "Continue with Google" button**
4. **Select a Google account** (or sign in if needed)
5. **Grant permissions** when prompted
6. **Wait for redirect** - You should be redirected back to your app
7. **Verify you're logged in** - You should see the home screen or dashboard

### On Signup Screen:
1. **Navigate to Signup screen**
2. **Tap "Continue with Google" button**
3. **Follow the same flow as above**

---

## ✅ Step 3: Verify in Supabase Dashboard

After successful sign-in, verify the user was created:

1. **Go to [Supabase Dashboard](https://app.supabase.com/)**
2. **Select your project**
3. **Navigate to:** Authentication → Users
4. **Look for the new user** - You should see:
   - Email address (from Google account)
   - Provider: `google`
   - Created timestamp
   - User ID

5. **Check the user profile:**
   - Go to: Table Editor → `user_profiles`
   - Find the user by their ID
   - Verify the profile was created automatically

---

## 🔍 Step 4: Check for Errors

### If Sign-In Works:
✅ **Success!** Google Sign-In is fully configured and working.

### If You See Errors:

#### Error: "redirect_uri_mismatch"
**Solution:**
- Double-check the redirect URL in Google Cloud Console matches exactly:
  ```
  https://ayniilyupwdstfsxdbbn.supabase.co/auth/v1/callback
  ```
- Verify the same URL is in Supabase → Authentication → URL Configuration
- Wait 2-5 minutes after making changes (propagation delay)
- Clear app data and try again

#### Error: "bad_oauth_cal" or "bad_oauth_call"
**Solution:**
- Check Supabase → Authentication → URL Configuration
- Ensure Site URL is: `https://ayniilyupwdstfsxdbbn.supabase.co` (base domain only)
- Verify redirect URL is added correctly
- Check that Google provider is enabled in Supabase

#### Error: "Developer Error" (Android)
**Solution:**
- Verify SHA-1 fingerprint is added to Google Cloud Console
- Ensure it matches: `3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA`
- Rebuild the app after adding SHA-1
- Clear app data and try again

#### Sign-In Opens Browser But Doesn't Return
**Solution:**
- Check AndroidManifest.xml has the deep link intent filter (already configured)
- Verify redirect URL in Supabase matches exactly
- Try clearing app data and rebuilding
- Check console logs for any errors

---

## 📱 Step 5: Test on Different Scenarios

### Test These Cases:

1. **First-time Google Sign-In:**
   - Should create a new user in Supabase
   - Should create a user profile automatically
   - Should navigate to home/dashboard

2. **Returning Google Sign-In:**
   - Should log in existing user
   - Should navigate to home/dashboard
   - Should not create duplicate user

3. **Cancel Sign-In:**
   - Tap "Continue with Google"
   - Cancel the Google account selection
   - Should return to login screen without error

4. **Switch Accounts:**
   - Sign in with one Google account
   - Sign out
   - Sign in with a different Google account
   - Should work correctly

---

## 🎨 Step 6: (Optional) Add Google Logo

The app works without the logo (uses a fallback icon), but for better UI:

1. **Download Google logo:**
   - Go to [Google Brand Resource Center](https://about.google/brand-resource-center/)
   - Download the official Google logo
   - Or use a simple Google "G" icon

2. **Save the logo:**
   - Save as: `assets/icons/google_logo.png`
   - Recommended size: 20x20 or 24x24 pixels

3. **Rebuild the app:**
   ```bash
   flutter run
   ```

The app will automatically use the logo if found, or fall back to an icon if not.

---

## 📊 Step 7: Monitor Logs

While testing, check the console logs for:

### Success Indicators:
```
🔐 Attempting Google sign-in...
📱 Mobile OAuth (Google) - Redirect URL: https://...
✅ Google sign-in initiated successfully
✅ OAuth sign-in successful via deep link
```

### Error Indicators:
```
❌ Google sign-in error: ...
❌ OAuth error detected: ...
```

---

## 🔐 Step 8: Production Checklist

Before releasing to production:

- [ ] Test Google Sign-In on a physical Android device
- [ ] Test Google Sign-In on Android emulator
- [ ] Verify user profiles are created correctly
- [ ] Test sign-out functionality
- [ ] Test account switching
- [ ] Add release SHA-1 fingerprint (if using release keystore)
- [ ] Test on different Android versions (if possible)
- [ ] Verify error handling works correctly

---

## 🎉 You're Done!

If Google Sign-In works correctly, you're all set! Users can now:

✅ Sign in with Google on the login screen
✅ Sign up with Google on the signup screen
✅ Have their accounts automatically created in Supabase
✅ Have their profiles automatically created in the database

---

## 🆘 Still Having Issues?

1. **Check the console logs** - Look for error messages
2. **Verify all configuration steps** - Go through the setup checklist again
3. **Wait 5-10 minutes** - Some changes take time to propagate
4. **Clear app data** - Uninstall and reinstall the app
5. **Check Supabase logs** - Go to Supabase Dashboard → Logs → Auth Logs
6. **Review the troubleshooting guide** - See `GOOGLE_SIGNIN_SETUP_COMPLETE.md`

---

## 📝 Quick Test Command

To quickly test if everything is configured:

```bash
# Rebuild and run
flutter clean
flutter pub get
flutter run

# Then test Google Sign-In in the app
```

---

**Need help?** Check the error messages in the console and refer to the troubleshooting section in `GOOGLE_SIGNIN_SETUP_COMPLETE.md`.


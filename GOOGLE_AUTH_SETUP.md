# Google Authentication Setup Guide

This guide will help you set up Google Sign-In for your Restaurant Coupons app using Supabase Auth.

---

## 📋 Prerequisites

- Supabase account and project
- Google Cloud Console account
- Flutter app already set up

---

## 🔧 Step 1: Configure Google Cloud Console

### 1.1 Create a Google Cloud Project

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Click **"Select a project"** → **"New Project"**
3. Enter project name: `restaurant-coupons-app`
4. Click **"Create"**

### 1.2 Enable Google+ API

1. In your project, go to **"APIs & Services"** → **"Library"**
2. Search for **"Google+ API"**
3. Click on it and press **"Enable"**

### 1.3 Configure OAuth Consent Screen

1. Go to **"APIs & Services"** → **"OAuth consent screen"**
2. Select **"External"** (for public app)
3. Click **"Create"**

4. Fill in required information:
   - **App name:** Restaurant Coupons App
   - **User support email:** Your email
   - **Developer contact email:** Your email
   - **App logo:** (Optional) Upload your app logo

5. Click **"Save and Continue"**

6. **Scopes:** Click **"Add or Remove Scopes"**
   - Select: `email`, `profile`, `openid`
   - Click **"Update"** → **"Save and Continue"**

7. **Test users:** (Optional for testing)
   - Add test user emails if needed
   - Click **"Save and Continue"**

8. Click **"Back to Dashboard"**

### 1.4 Create OAuth 2.0 Credentials

1. Go to **"APIs & Services"** → **"Credentials"**
2. Click **"+ Create Credentials"** → **"OAuth client ID"**

#### For Web Application:
1. Select **"Web application"**
2. Name: `Restaurant Coupons Web`
3. **Authorized JavaScript origins:**
   - Add: `https://your-project-ref.supabase.co`
4. **Authorized redirect URIs:**
   - Add: `https://your-project-ref.supabase.co/auth/v1/callback`
5. Click **"Create"**
6. **Copy the Client ID and Client Secret** (you'll need these)

#### For Android:
1. Click **"+ Create Credentials"** → **"OAuth client ID"**
2. Select **"Android"**
3. Name: `Restaurant Coupons Android`
4. **Package name:** Get from `android/app/build.gradle` → `applicationId`
   - Example: `com.example.restaurantcoupons_app`
5. **SHA-1 certificate fingerprint:**
   
   **Debug SHA-1** (for development):
   ```bash
   # On Windows
   keytool -list -v -alias androiddebugkey -keystore "%USERPROFILE%\.android\debug.keystore" -storepass android -keypass android
   
   # On Mac/Linux
   keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android
   ```
   
   **Release SHA-1** (for production):
   ```bash
   # For your release keystore
   keytool -list -v -keystore /path/to/your-release-key.keystore -alias your-alias
   ```

6. Copy the SHA-1 fingerprint (long string like `AA:BB:CC:...`)
7. Paste into the form
8. Click **"Create"**
9. **Copy the Client ID** (format: `xxxxx.apps.googleusercontent.com`)

#### For iOS:
1. Click **"+ Create Credentials"** → **"OAuth client ID"**
2. Select **"iOS"**
3. Name: `Restaurant Coupons iOS`
4. **Bundle ID:** Get from `ios/Runner/Info.plist` → `CFBundleIdentifier`
   - Example: `com.example.restaurantcouponsApp`
5. Click **"Create"**
6. **Copy the Client ID**

---

## 🔐 Step 2: Configure Supabase

### 2.1 Add Google Provider

1. Go to your [Supabase Dashboard](https://app.supabase.com/)
2. Select your project
3. Go to **"Authentication"** → **"Providers"**
4. Find **"Google"** and click to expand

### 2.2 Enter Credentials

1. **Enable Google provider:** Toggle ON
2. **Client ID (for OAuth):** Paste your **Web Client ID** from Google Cloud Console
3. **Client Secret (for OAuth):** Paste your **Web Client Secret**
4. **Authorized Client IDs:** Add your platform-specific Client IDs:
   ```
   YOUR_ANDROID_CLIENT_ID.apps.googleusercontent.com
   YOUR_IOS_CLIENT_ID.apps.googleusercontent.com
   ```
5. Click **"Save"**

### 2.3 Note Your Redirect URL

Copy this URL (you've already added it to Google Console):
```
https://your-project-ref.supabase.co/auth/v1/callback
```

---

## 📱 Step 3: Add Dependencies to Flutter

### 3.1 Update pubspec.yaml

Add these packages:

```yaml
dependencies:
  # ... existing dependencies
  google_sign_in: ^6.2.1
  sign_in_with_apple: ^6.1.3  # Optional: for Apple Sign-In
```

### 3.2 Install packages

```bash
flutter pub get
```

---

## 🤖 Step 4: Configure Android

### 4.1 Update AndroidManifest.xml

Open `android/app/src/main/AndroidManifest.xml` and add:

```xml
<manifest ...>
    <!-- Add internet permission -->
    <uses-permission android:name="android.permission.INTERNET"/>
    
    <application ...>
        <!-- Your existing code -->
        
        <!-- Add this at the end, before </application> -->
    </application>
</manifest>
```

### 4.2 Update build.gradle (app level)

Open `android/app/build.gradle`:

```gradle
android {
    defaultConfig {
        // Make sure minSdkVersion is at least 21
        minSdkVersion 21
        // ... other config
    }
}
```

---

## 🍎 Step 5: Configure iOS

### 5.1 Update Info.plist

Open `ios/Runner/Info.plist` and add:

```xml
<dict>
    <!-- Your existing keys -->
    
    <!-- Add Google Sign-In URL Scheme -->
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <!-- Replace with your REVERSED Client ID -->
                <string>com.googleusercontent.apps.YOUR_CLIENT_ID_REVERSED</string>
            </array>
        </dict>
    </array>
    
    <!-- Add for deep linking -->
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>your-supabase-project-ref</string>
            </array>
        </dict>
    </array>
</dict>
```

### 5.2 Update minimum deployment target

Open `ios/Podfile`:

```ruby
platform :ios, '12.0'  # At least iOS 12
```

Then run:
```bash
cd ios
pod install
cd ..
```

---

## 💻 Step 6: Implement Google Sign-In in Flutter

### 6.1 Create Google Auth Service

Create `lib/services/google_auth_service.dart`:

```dart
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GoogleAuthService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    // Add your Web Client ID from Google Cloud Console
    clientId: 'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com',
    serverClientId: 'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com',
  );

  final SupabaseClient _supabase = Supabase.instance.client;

  /// Sign in with Google
  Future<AuthResponse?> signInWithGoogle() async {
    try {
      // Trigger Google Sign-In flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      
      if (googleUser == null) {
        // User canceled the sign-in
        return null;
      }

      // Obtain auth details
      final GoogleSignInAuthentication googleAuth = 
          await googleUser.authentication;

      // Get tokens
      final String? accessToken = googleAuth.accessToken;
      final String? idToken = googleAuth.idToken;

      if (accessToken == null || idToken == null) {
        throw Exception('Failed to get Google auth tokens');
      }

      // Sign in to Supabase with Google credentials
      final response = await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );

      return response;
    } catch (e) {
      print('Error signing in with Google: $e');
      rethrow;
    }
  }

  /// Sign out
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _supabase.auth.signOut();
  }

  /// Check if user is signed in
  bool isSignedIn() {
    return _supabase.auth.currentUser != null;
  }

  /// Get current user
  User? getCurrentUser() {
    return _supabase.auth.currentUser;
  }
}
```

### 6.2 Update Login Screen

Update your login screen to include Google Sign-In button:

```dart
import 'package:flutter/material.dart';
import '../../services/google_auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GoogleAuthService _googleAuthService = GoogleAuthService();
  bool _isLoading = false;

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    
    try {
      final response = await _googleAuthService.signInWithGoogle();
      
      if (response != null && mounted) {
        // Navigate to home screen
        Navigator.pushReplacementNamed(context, '/home');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to sign in: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Your existing email/password login widgets
              
              const SizedBox(height: 24),
              
              // Divider
              Row(
                children: [
                  Expanded(child: Divider()),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('OR'),
                  ),
                  Expanded(child: Divider()),
                ],
              ),
              
              const SizedBox(height: 24),
              
              // Google Sign-In Button
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _signInWithGoogle,
                icon: Image.asset(
                  'assets/icons/google_logo.png',
                  height: 24,
                  width: 24,
                ),
                label: Text(_isLoading 
                    ? 'Signing in...' 
                    : 'Continue with Google'
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87,
                  minimumSize: Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
```

---

## 🎨 Step 7: Add Google Logo Asset

### 7.1 Download Google Logo

Download the official Google logo from [Google Brand Resource Center](https://about.google/brand-resource-center/)

Or use this SVG:
- Save as `assets/icons/google_logo.png`

### 7.2 Update pubspec.yaml

Ensure assets are included:
```yaml
flutter:
  assets:
    - assets/icons/google_logo.png
```

---

## 🧪 Step 8: Testing

### Test on Android:
```bash
flutter run
```

### Test on iOS:
```bash
flutter run
```

### Test Flow:
1. Tap "Continue with Google"
2. Select Google account
3. Grant permissions
4. Should redirect to home screen
5. Check Supabase Dashboard → Authentication → Users

---

## 🐛 Common Issues & Solutions

### Issue 1: "Developer Error" on Android
**Solution:** 
- Double-check SHA-1 fingerprint matches
- Make sure package name in Google Console matches `applicationId` in `build.gradle`

### Issue 2: "Error 400: redirect_uri_mismatch"
**Solution:**
- Verify redirect URI in Google Console matches Supabase callback URL exactly
- Format: `https://your-project-ref.supabase.co/auth/v1/callback`

### Issue 3: iOS Sign-In doesn't work
**Solution:**
- Check reversed Client ID in `Info.plist`
- Ensure URL scheme is correctly formatted
- Run `pod install` after updating iOS config

### Issue 4: "PlatformException(sign_in_failed)"
**Solution:**
- Clear app data and cache
- Uninstall and reinstall app
- Check Google Cloud Console credentials are enabled

### Issue 5: User signs in but not saved to Supabase
**Solution:**
- Check Supabase logs for errors
- Verify email provider is enabled in Supabase
- Check database policies allow user creation

---

## 📝 Additional Features

### Auto-Create User Profile

Add this to your auth service:

```dart
Future<void> createUserProfile(User user) async {
  final existingProfile = await _supabase
      .from('user_profiles')
      .select()
      .eq('id', user.id)
      .maybeSingle();

  if (existingProfile == null) {
    await _supabase.from('user_profiles').insert({
      'id': user.id,
      'email': user.email,
      'full_name': user.userMetadata?['full_name'],
      'photo_url': user.userMetadata?['avatar_url'],
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
```

Call after successful sign-in:
```dart
if (response != null && response.user != null) {
  await createUserProfile(response.user!);
}
```

---

## 🔐 Security Best Practices

1. **Never commit credentials** to version control
2. Use **environment variables** for sensitive data
3. Enable **Row Level Security (RLS)** in Supabase
4. Implement **token refresh** logic
5. Add **rate limiting** for auth attempts
6. Use **HTTPS** for all network requests

---

## 📚 Additional Resources

- [Supabase Auth Documentation](https://supabase.com/docs/guides/auth)
- [Google Sign-In Flutter Package](https://pub.dev/packages/google_sign_in)
- [Google Cloud Console](https://console.cloud.google.com/)
- [Google Identity Platform](https://developers.google.com/identity)

---

## ✅ Checklist

- [ ] Created Google Cloud project
- [ ] Enabled Google+ API
- [ ] Configured OAuth consent screen
- [ ] Created OAuth credentials (Web, Android, iOS)
- [ ] Added credentials to Supabase
- [ ] Updated pubspec.yaml dependencies
- [ ] Configured Android (AndroidManifest, build.gradle)
- [ ] Configured iOS (Info.plist, Podfile)
- [ ] Implemented GoogleAuthService
- [ ] Updated login screen UI
- [ ] Added Google logo asset
- [ ] Tested on Android device/emulator
- [ ] Tested on iOS device/simulator
- [ ] Verified user creation in Supabase

---

**Need Help?** Check the troubleshooting section or feel free to ask! 🚀

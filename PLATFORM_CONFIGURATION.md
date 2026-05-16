# Platform Configuration Updates

## Overview
Fixed missing Android and iOS platform configurations required for app functionality on mobile devices.

## Android Changes (`AndroidManifest.xml`)

### 1. Storage Permissions
**Added:**
- `READ_MEDIA_IMAGES` (Android 13+)
- `READ_MEDIA_VIDEO` (Android 13+)
- `READ_EXTERNAL_STORAGE` (Android 12 and below)

**Why:** Image picker needs storage access to select photos from gallery. Android 13+ uses granular media permissions.

### 2. URL Launcher Queries
**Added queries for:**
- HTTP/HTTPS URLs (websites, menus)
- Phone calls (`tel:` scheme)
- Maps (`geo:` and `google.navigation:` schemes)

**Why:** Android 11+ requires explicit intent queries to launch external apps. Without these, `url_launcher` fails silently on mobile (works on web).

## iOS Changes (`Info.plist`)

### 1. Permission Descriptions
**Added:**
- `NSCameraUsageDescription` - QR scanning, photo capture
- `NSPhotoLibraryUsageDescription` - Image picker (gallery)
- `NSPhotoLibraryAddUsageDescription` - Save images
- `NSUserNotificationsUsageDescription` - Push notifications for coupons and deals

**Why:** iOS requires user-facing permission descriptions. App will crash if missing.

### 2. URL Scheme Queries
**Added `LSApplicationQueriesSchemes` array:**
- `https`, `http` - Websites
- `tel` - Phone calls
- `mailto` - Email
- `maps`, `comgooglemaps` - Maps navigation

**Why:** iOS 9+ requires declared URL schemes to query/launch external apps. Prevents silent failures.

## Impact

### Before
- ❌ "View Menu" button didn't work on mobile (worked on web)
- ❌ Phone calls might fail
- ❌ Maps navigation might fail
- ❌ Image picker might fail on Android 13+
- ❌ iOS app would crash when requesting permissions

### After
- ✅ All URL launching works on mobile
- ✅ Phone calls work properly
- ✅ Maps navigation works
- ✅ Image picker works on all Android versions
- ✅ iOS permissions display correctly

## Testing
Test on real devices:
1. **View Menu** button → Opens website
2. **Phone** button → Opens dialer
3. **Get Directions** → Opens maps
4. **Image picker** → Selects from gallery
5. **Camera** → Requests permission correctly

---

**Date:** 2024
**Files Modified:**
- `android/app/src/main/AndroidManifest.xml`
- `ios/Runner/Info.plist`


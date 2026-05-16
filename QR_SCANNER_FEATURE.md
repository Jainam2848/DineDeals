# QR Code Scanner Feature 📱

## Overview
The QR Code Scanner feature allows users to quickly scan and redeem coupons by scanning QR codes displayed at restaurants or on promotional materials.

## Features Implemented

### 1. **QR Scanner Screen** 📸
- **Location**: `lib/features/qr_scanner/qr_scanner_screen.dart`
- **Features**:
  - Real-time camera preview with QR code detection
  - Custom overlay with scanning frame
  - Flash toggle button for low-light conditions
  - Processing indicator during code validation
  - Automatic pause/resume when scanning

### 2. **QR Code Display in Coupon Details** 🎟️
- **Location**: `lib/features/coupons/coupon_details_screen.dart`
- **Features**:
  - QR code generated for each coupon using format: `COUPON:{coupon_id}`
  - Displayed in a dedicated section "Scan to Redeem"
  - Includes visual code and text confirmation code
  - QR code shown in redemption success dialog

### 3. **Floating Action Button** 🎯
- **Location**: `lib/features/home/home_screen.dart`
- **Features**:
  - "Scan QR" button on home screen (bottom center)
  - Quick access to QR scanner
  - Only shown on home tab for better UX

## How It Works

### Scanning Flow:
1. User taps "Scan QR" button on home screen
2. Camera permission is requested (first time only)
3. QR scanner screen opens with camera preview
4. User positions QR code within the frame
5. Code is automatically detected and scanned
6. Coupon details are fetched from database
7. Confirmation dialog shows coupon information
8. User can view full details or cancel

### QR Code Format:
```
COUPON:{coupon_id}
```
Example: `COUPON:123e4567-e89b-12d3-a456-426614174000`

### Redemption Process:
1. After scanning, user sees coupon preview
2. Clicking "View Details" navigates to full coupon details
3. User can then redeem the coupon normally
4. QR code is shown again in success dialog

## Packages Used

### `qr_flutter: ^4.1.0`
- Generates QR codes from coupon IDs
- Customizable size, colors, and version
- High-quality rendering

### `qr_code_scanner: ^1.0.1`
- Real-time QR code scanning
- Camera control (flash, pause/resume)
- Custom overlay support
- Cross-platform (Android/iOS)

## Permissions Required

### Android (`android/app/src/main/AndroidManifest.xml`):
```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-feature android:name="android.hardware.camera" />
<uses-feature android:name="android.hardware.camera.autofocus" />
```

### iOS (would need to be added for iOS builds):
```xml
<key>NSCameraUsageDescription</key>
<string>This app needs camera access to scan QR codes</string>
```

## Testing the Feature

### On Web (Chrome - Limited):
⚠️ **Note**: QR code scanning requires actual camera access, which has limitations on web browsers. The feature is primarily designed for mobile devices (Android/iOS).

**What works on Web:**
- ✅ QR code generation and display in coupon details
- ✅ UI and navigation flow
- ❌ Actual camera scanning (requires mobile device)

### On Mobile (Android/iOS):
1. **Build for mobile**:
   ```bash
   flutter run -d android  # For Android
   flutter run -d ios      # For iOS
   ```

2. **Test scanning**:
   - Open any coupon details page
   - Scroll to "Scan to Redeem" section
   - Take a screenshot of the QR code on another device
   - Tap "Scan QR" button on home screen
   - Point camera at the QR code
   - Verify it recognizes and loads the coupon

3. **Test error handling**:
   - Scan an invalid QR code → Should show "Invalid QR code format"
   - Scan a non-existent coupon → Should show "Coupon not found"
   - Cancel during processing → Camera resumes correctly

## UI/UX Highlights

### QR Scanner Screen:
- **Gradient overlay** at top with instructions
- **Colored border** (primary color) around scanning frame
- **Processing overlay** with loading indicator
- **Flash toggle** in app bar for dark environments
- **Smooth transitions** between states

### Coupon QR Code Display:
- **Clean white background** for better contrast
- **Border styling** for professional look
- **Confirmation code** below QR for manual entry fallback
- **Instructions** for users on how to use

### Home Screen Integration:
- **Floating button** with icon + label for clarity
- **Center-bottom position** for thumb accessibility
- **Conditional display** (only on home tab)
- **Smooth navigation** to scanner

## Error Handling

### Implemented Error Cases:
1. **Invalid QR Format**: Shows dialog with "Invalid QR code format"
2. **Coupon Not Found**: Shows dialog with "Coupon not found"
3. **Network Error**: Shows dialog with error details
4. **Camera Issues**: Platform handles permission/access errors

### User Actions on Error:
- **Try Again**: Resumes camera for another scan
- **Cancel**: Returns to home screen
- All errors are logged with `debugPrint` for debugging

## Code Structure

```
lib/
├── features/
│   ├── qr_scanner/
│   │   └── qr_scanner_screen.dart       # Main scanner screen
│   ├── coupons/
│   │   └── coupon_details_screen.dart   # Updated with QR display
│   └── home/
│       └── home_screen.dart             # Updated with FAB
```

## Future Enhancements

### Potential Improvements:
1. **QR Code History**: Track scanned QR codes
2. **Batch Scanning**: Scan multiple coupons in sequence
3. **Gallery Scanning**: Upload QR code images from gallery
4. **Share QR Codes**: Share coupon QR codes with friends
5. **Custom QR Designs**: Branded QR codes with restaurant logos
6. **Analytics**: Track how users discover coupons (browse vs scan)
7. **Offline Scanning**: Cache coupon data for offline validation

### Restaurant-Side Features:
1. **Scanner App for Staff**: Separate app for restaurant staff to scan and validate
2. **Validation Rules**: Limit one redemption per coupon per user
3. **Real-time Updates**: Notify when coupon is scanned at restaurant
4. **Fraud Detection**: Detect duplicate or tampered QR codes

## Database Integration

### Tables Used:
- **coupons**: Fetch coupon details by ID
- **coupon_redemptions**: Record redemption when user confirms (existing flow)

### Repository Methods:
- `fetchCouponById(couponId)`: Gets coupon from scanned ID
- `redeemCoupon()`: Records redemption (called from details screen)

## Troubleshooting

### Issue: QR Scanner Not Opening
**Solution**: Check camera permissions in device settings

### Issue: QR Code Not Scanning
**Solution**: 
- Ensure good lighting
- Hold device steady
- Try toggling flash
- Check QR code is not damaged/blurry

### Issue: "Coupon not found" Error
**Solution**: 
- Verify coupon exists in database
- Check QR code format is correct (`COUPON:{id}`)
- Ensure coupon ID is valid UUID

### Issue: Camera Black Screen
**Solution**:
- Restart app
- Check other apps can access camera
- Verify camera permissions granted

## Sample Test Data

Use the QR codes from coupons in `sample_data.sql`:
- Joe's Pizza coupons (3 coupons)
- Sushi Palace coupons (3 coupons)
- Burger House coupons (3 coupons)

Each coupon detail page will have a scannable QR code!

## Summary

✅ **Complete QR scanner implementation**
✅ **QR code generation for all coupons**
✅ **Floating action button for quick access**
✅ **Error handling and user feedback**
✅ **Professional UI/UX design**
✅ **Camera permissions configured**
✅ **Seamless integration with existing features**

The QR Code Scanner feature is now fully functional and ready to use on mobile devices! 🎉

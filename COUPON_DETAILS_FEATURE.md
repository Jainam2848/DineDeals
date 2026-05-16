# Coupon Details Screen - Feature Documentation

## 📍 Location
`lib/features/coupons/coupon_details_screen.dart`

## ✨ Features Implemented

### 1. **Beautiful Details UI**
- Expandable image header with app bar
- Large discount badge display
- Status chips (Active/Expired/Redeemed)
- Smooth scroll with custom sliver app bar

### 2. **Restaurant Information**
- Restaurant card with image, name, and rating
- Cuisine types display
- Address and location
- Verified badge for verified restaurants
- Tap to navigate to restaurant details (coming soon)

### 3. **Comprehensive Coupon Info**
- Full description
- Valid period (start/end dates)
- Days remaining calculator
- Availability tracker with progress bar
- Terms & Conditions section

### 4. **Redemption System**
- "Redeem Coupon" button at bottom
- Confirmation dialog before redemption
- Success dialog with confirmation code
- QR code placeholder for staff verification
- Prevents duplicate redemptions
- Disabled for expired/invalid coupons

### 5. **Smart State Management**
- Riverpod providers for data fetching
- Auto-refresh after redemption
- Separate providers for:
  - Coupon details
  - Restaurant details
  - Redemption status

### 6. **User Actions**
- Share button (placeholder for share_plus)
- Save/Bookmark button (placeholder)
- Back navigation

## 🔧 Technical Implementation

### Providers Created
```dart
// Fetches coupon with restaurant info
final couponDetailsProvider = FutureProvider.family<Coupon, String>

// Fetches full restaurant details
final restaurantDetailsProvider = FutureProvider.family<Restaurant, String>

// Checks if user already redeemed
final hasRedeemedProvider = FutureProvider.family<bool, String>
```

### Key Methods
- `_redeemCoupon()` - Handles redemption flow with confirmation
- `_buildRestaurantSection()` - Displays restaurant info card
- `_buildSection()` - Reusable section builder
- `_buildRedeemButton()` - Bottom action button

### Database Integration
- Uses `CouponRepository.fetchCouponById()`
- Uses `RestaurantRepository.fetchRestaurantById()`
- Uses `CouponRepository.redeemCoupon()` for redemption
- Uses `CouponRepository.hasUserRedeemedCoupon()` for status check

## 🎨 UI Components

### Sections
1. **Hero Image** - Full-width image with overlay
2. **Header** - Discount badge + title + status chips
3. **Restaurant Card** - Interactive card with restaurant info
4. **About Offer** - Full description text
5. **Valid Period** - Start/end dates with countdown
6. **Availability** - Usage limit with progress bar
7. **Terms & Conditions** - Bullet point list
8. **Bottom Button** - Fixed redeem button

### Status States
- ✅ Active - Green chip
- ❌ Expired - Red chip  
- ⭐ Redeemed - Amber chip with bookmark icon

## 🚀 Navigation

### From CouponCard
```dart
Navigator.pushNamed(
  context,
  '/coupon-details',
  arguments: coupon.id,
);
```

### Route Setup (main.dart)
```dart
onGenerateRoute: (settings) {
  if (settings.name == '/coupon-details') {
    final couponId = settings.arguments as String;
    return MaterialPageRoute(
      builder: (context) => CouponDetailsScreen(couponId: couponId),
    );
  }
}
```

## 📦 Dependencies Used
- `flutter_riverpod` - State management
- `cached_network_image` - Image loading
- `intl` - Date formatting (DateFormat)

## 🎯 User Flow

1. **User taps coupon card** on home screen
2. **Navigate to details** with coupon ID
3. **View full information** about coupon and restaurant
4. **Tap "Redeem Coupon"** button
5. **Confirm redemption** in dialog
6. **See success message** with confirmation code
7. **Show to staff** to complete transaction

## 🔄 State Updates

After redemption:
- `hasRedeemedProvider` is invalidated and refetched
- Button changes to "Already Redeemed" (disabled)
- Redeemed chip appears in status row
- Bookmark icon turns amber

## 🐛 Error Handling

- Network errors show error screen with retry
- Invalid coupon IDs show error message
- Failed redemptions show snackbar
- Loading states for all async operations

## 📝 Next Steps / TODOs

1. Add QR code generation (use `qr_flutter` package)
2. Implement share functionality (use `share_plus` package)
3. Add save/bookmark to database
4. Navigate to restaurant details screen
5. Add photo gallery for coupon images
6. Add map view showing restaurant location
7. Add "Report Issue" button
8. Add coupon usage history view

## 🎨 Customization Points

### Colors
- Primary: Orange (#FF6B35) - Discount badges
- Secondary: Blue (#004E89) - Status chips
- Success: Green - Active status
- Error: Red - Expired status
- Warning: Amber - Redeemed status

### Text Styles
- Headline: Bold titles
- Body: Description text
- Caption: Metadata (dates, counts)

## 🧪 Testing Checklist

- [ ] Load coupon details from database
- [ ] Display restaurant information
- [ ] Calculate days remaining correctly
- [ ] Show proper status (active/expired)
- [ ] Redeem coupon successfully
- [ ] Prevent duplicate redemption
- [ ] Show confirmation code after redemption
- [ ] Handle expired coupons (disable button)
- [ ] Handle network errors gracefully
- [ ] Navigate back to home screen

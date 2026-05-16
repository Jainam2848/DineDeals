# Analytics Feature Implementation

## Overview
Complete analytics feature for premium restaurant subscribers, providing insights into coupon performance, views, redemptions, and saves.

## What Was Implemented

### 1. Database Setup (`database/analytics_setup.sql`)
- **coupon_views table**: Tracks when users view coupons
- **5 Analytics Functions**:
  - `get_analytics_summary()` - Total views and redemptions
  - `get_redemptions_over_time()` - Redemptions by day/week/month
  - `get_coupon_views_over_time()` - Views by day/week/month
  - `get_top_performing_coupons()` - Top coupons by redemptions
  - `get_most_saved_coupons()` - Most saved coupons

### 2. Backend Service (`lib/services/restaurant/analytics_service.dart`)
- `AnalyticsService` class with methods to:
  - Get analytics summary
  - Get redemptions over time
  - Get coupon views over time
  - Get top performing coupons
  - Get most saved coupons
  - Track coupon views

### 3. Analytics Screen (`lib/features/restaurant/dashboard/analytics_screen.dart`)
- **Period Selector**: Day/Week/Month toggle
- **Summary Cards**: Total Views and Redemptions
- **Redemptions Chart**: Line chart showing redemptions over time
- **Top Performing Coupons**: Ranked list with medals (🥇🥈🥉)
- **Most Saved Coupons**: List with save counts and conversion rates

### 4. Dashboard Integration (`lib/features/restaurant/dashboard/dashboard_home_tab.dart`)
- Analytics card appears only for premium subscribers
- Card shows analytics icon and navigates to analytics screen
- Automatically hidden for basic plan users

### 5. View Tracking (`lib/features/user/coupons/coupon_details_screen.dart`)
- Automatically tracks coupon views when users open coupon details
- Tracks view source (home, search, direct, etc.)
- Works for both authenticated and anonymous users

## Setup Instructions

### Step 1: Run Database Migration
1. Open Supabase Dashboard → SQL Editor
2. Copy and paste the contents of `database/analytics_setup.sql`
3. Click "Run"
4. Verify functions are created (check Functions tab)

### Step 2: Install Dependencies
```bash
flutter pub get
```
This will install `fl_chart` for the charts.

### Step 3: Test the Feature
1. Login as a restaurant owner with Premium subscription
2. Navigate to Dashboard → Home tab
3. You should see "Analytics Dashboard" card
4. Tap to view analytics

## Features

### Analytics Metrics Displayed

1. **Redemptions by Day/Week/Month**
   - Line chart showing redemption trends
   - Total redemptions summary
   - Date labels based on selected period

2. **Coupon Views**
   - Total views in summary card
   - Views tracked automatically when coupons are viewed

3. **Most Saved Coupons**
   - List of coupons sorted by save count
   - Shows saves, redemptions, and conversion rate
   - "Popular" badge for coupons with 50+ saves

4. **Top Performing Coupons (by Redemptions)**
   - Ranked list with medal icons for top 3
   - Shows redemptions, saves, views, and conversion rate
   - Color-coded cards for top performers

### Premium-Only Access
- Analytics card only appears for premium subscribers
- Automatically hidden when downgrading to basic plan
- Uses subscription status provider to check access

## Data Flow

1. **View Tracking**: When user views coupon → `AnalyticsService.trackCouponView()` → Inserts into `coupon_views` table
2. **Analytics Loading**: User opens analytics → `AnalyticsService` calls database functions → Returns formatted data
3. **Display**: Data rendered in charts and lists with period filtering

## Database Functions Details

### `get_redemptions_over_time(restaurant_id, period)`
- Returns: `{date, redemptions}` for each day in period
- Periods: 'day' (last 24h), 'week' (last 7 days), 'month' (last 30 days)

### `get_top_performing_coupons(restaurant_id, period, limit)`
- Returns: Top coupons by redemptions
- Includes: coupon_id, title, redemptions, saves, views, conversion_rate
- Sorted by redemptions DESC

### `get_most_saved_coupons(restaurant_id, period, limit)`
- Returns: Coupons sorted by save count
- Includes: coupon_id, title, saves, redemptions, views, save_to_redemption_rate
- Only returns coupons with at least 1 save

## UI Components

- **Period Selector**: Pill buttons for Day/Week/Month
- **Summary Cards**: Large numbers with icons (Views: 👁️, Redemptions: ✅)
- **Line Chart**: Smooth curve with gradient fill for redemptions
- **Coupon Cards**: Ranked lists with metrics and badges
- **Empty States**: Friendly messages when no data available

## Future Enhancements

- Add views chart (data is already being collected)
- Add comparison with previous period
- Add export functionality
- Add more detailed time-based breakdowns
- Add customer retention metrics

## Notes

- View tracking is non-blocking (won't affect app performance)
- Analytics queries are optimized with indexes
- All functions use SECURITY DEFINER for proper access control
- RLS policies ensure restaurant owners only see their own data


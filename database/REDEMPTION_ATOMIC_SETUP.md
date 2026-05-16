# Atomic Coupon Redemption Setup

This document explains how to set up the atomic coupon redemption function that prevents race conditions and duplicate redemptions.

## Problem

The previous implementation had a race condition where:
1. Two users could simultaneously check if `used_count < total_limit`
2. Both would pass the check
3. Both would redeem, exceeding the limit

Additionally, users could redeem the same coupon multiple times if the duplicate check wasn't enforced at the database level.

## Solution

The `redeem_coupon_atomic` function performs all checks and updates in a single database transaction with row-level locking, ensuring:
- Only one redemption can happen at a time per coupon
- Total limit is enforced atomically
- Duplicate redemptions are prevented
- All operations succeed or fail together

## Setup Instructions

1. **Run the SQL function in Supabase:**
   - Open your Supabase project dashboard
   - Go to SQL Editor
   - Copy and paste the contents of `redeem_coupon_atomic_function.sql`
   - Click "Run" to execute

2. **Verify the function was created:**
   ```sql
   SELECT proname, prosrc 
   FROM pg_proc 
   WHERE proname = 'redeem_coupon_atomic';
   ```

3. **Test the function:**
   ```sql
   -- Test successful redemption
   SELECT redeem_coupon_atomic(
     'your-coupon-id'::uuid,
     'your-user-id'::uuid,
     'qr'::text
   );
   
   -- Should return: {"success": true, "message": "Coupon redeemed successfully"}
   
   -- Test duplicate redemption (should fail)
   SELECT redeem_coupon_atomic(
     'your-coupon-id'::uuid,
     'your-user-id'::uuid,
     'qr'::text
   );
   
   -- Should return: {"success": false, "error": "You have already redeemed this coupon"}
   ```

## How It Works

1. **Row Locking:** Uses `FOR UPDATE` to lock the coupon row, preventing concurrent modifications
2. **Validation:** Checks coupon exists, is active, hasn't reached limit, and user hasn't redeemed
3. **Atomic Insert:** Inserts redemption record and increments `used_count` in the same transaction
4. **Error Handling:** Returns JSON with success/error status instead of throwing exceptions

## Integration

The Flutter app's `CouponRepository.redeemCoupon()` method now calls this function via RPC:

```dart
final response = await _client.rpc(
  'redeem_coupon_atomic',
  params: {
    'p_coupon_id': couponId,
    'p_user_id': userId,
    'p_method': method,
  },
);
```

## Benefits

- **No Race Conditions:** Database-level locking ensures only one redemption at a time
- **Data Integrity:** All checks and updates happen atomically
- **Better Error Messages:** Returns specific error messages for different failure cases
- **Performance:** Single database round-trip instead of multiple queries
- **Security:** Prevents limit bypass and duplicate redemptions at the database level

## Rollback

If you need to revert to the old implementation:

1. Update `CouponRepository.redeemCoupon()` to use the old multi-query approach
2. The SQL function can remain in the database (it won't be called)

## Notes

- The function uses `SECURITY DEFINER` to run with elevated privileges (required for row locking)
- Permissions are granted to `authenticated` role only
- The function returns JSON for easy parsing in the Flutter app


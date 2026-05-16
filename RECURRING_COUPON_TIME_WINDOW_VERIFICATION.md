# Recurring Coupon Time Window Implementation Verification

This document verifies the complete implementation of recurring coupon time windows, ensuring users can see coupons every day but only redeem them during the specified time window on the recurrence day.

## Implementation Summary

### 1. Database Schema Changes ✅
- **Migration File**: `database/add_recurring_coupon_time_columns.sql`
- **Changes**: Added `start_time` and `end_time` columns (TIME type) to `recurring_coupons` table
- **Status**: Ready to run in Supabase SQL Editor

### 2. Model Updates ✅
- **File**: `lib/models/recurring_coupon.dart`
- **Changes**: Added `startTime` and `endTime` fields to `RecurringCoupon` class
- **Status**: ✅ Implemented

### 3. Display Logic Updates ✅
- **File**: `lib/models/coupon_display_item.dart`
- **Changes**:
  - `nextAvailableDate` now returns today if today is the recurrence day
  - `nextAvailableDateText` shows time window (e.g., "Available Today 10AM - 2PM")
  - `canRedeem` checks time window for recurring coupons
  - Added `_isWithinTimeWindow()` helper method
- **Status**: ✅ Implemented

### 4. UI Updates ✅
- **File**: `lib/widgets/user/coupon_card.dart`
- **Changes**: `_buildDaysRemaining()` shows time window when today is recurrence day
- **Status**: ✅ Implemented

### 5. Database Redemption Function ✅
- **File**: `database/setup_coupon_redemption.sql`
- **Changes**: `redeem_coupon_atomic()` now checks time window for recurring coupons
- **Status**: ✅ Updated - **REQUIRES RE-RUNNING IN SUPABASE**

### 6. Coupon Instance Creation ✅
- **File**: `database/subscription_schema.sql`
- **Changes**: `create_recurring_coupon_instances()` uses `start_time` when creating instances
- **Status**: ✅ Updated - **REQUIRES RE-RUNNING IN SUPABASE**

## Complete Flow Verification

### Step 1: Restaurant Creates Recurring Coupon
**Action**: Restaurant creates a recurring coupon with:
- Recurrence: Weekly (Monday)
- Time Window: 10:00 AM - 2:00 PM
- Duration: 1 day

**Expected Result**:
- ✅ `recurring_coupons` table has new row with `start_time = '10:00:00'` and `end_time = '14:00:00'`
- ✅ `next_creation_date` is set to next Monday at 10:00 AM

**Code Path**: `RecurringCouponService.createRecurringCoupon()`

---

### Step 2: User Views Coupons (Not Recurrence Day)
**Scenario**: Today is Wednesday, recurrence day is Monday

**Expected Result**:
- ✅ Coupon is visible in the list
- ✅ Shows "Available in X days" (where X = days until Monday)
- ✅ Redemption button is disabled
- ✅ Tapping shows message: "Available in X days"

**Code Path**: `CouponDisplayItem.nextAvailableDateText` → `CouponCard._buildDaysRemaining()`

---

### Step 3: User Views Coupons (Recurrence Day - Before Window)
**Scenario**: Today is Monday, current time is 9:00 AM, window is 10:00 AM - 2:00 PM

**Expected Result**:
- ✅ Coupon is visible in the list
- ✅ Shows "Today 10AM-2PM" (or "Available Today 10:00 AM - 2:00 PM")
- ✅ Redemption button is **disabled** (outside time window)
- ✅ Tapping shows message: "This coupon can only be redeemed between 10:00 and 14:00"

**Code Path**: 
- `CouponDisplayItem.nextAvailableDateText` → Shows time window
- `CouponDisplayItem.canRedeem` → Returns `false` (outside window)
- `CouponCard._canRedeem` → Disables button

---

### Step 4: User Views Coupons (Recurrence Day - Within Window)
**Scenario**: Today is Monday, current time is 11:00 AM, window is 10:00 AM - 2:00 PM

**Expected Result**:
- ✅ Coupon is visible in the list
- ✅ Shows "Today 10AM-2PM"
- ✅ Redemption button is **enabled** (within time window)
- ✅ User can tap to redeem

**Code Path**: 
- `CouponDisplayItem.canRedeem` → Returns `true` (within window)
- `CouponCard._canRedeem` → Enables button

---

### Step 5: User Attempts Redemption (Within Window)
**Scenario**: User taps redeem button at 11:00 AM on Monday

**Expected Result**:
- ✅ Frontend validation passes (`canRedeem = true`)
- ✅ API call to `redeem_coupon_atomic()` succeeds
- ✅ Database function checks time window: ✅ PASS (11:00 AM is between 10:00 AM - 2:00 PM)
- ✅ Redemption record created
- ✅ Success message shown

**Code Path**: 
- `CouponRepository.redeemCoupon()` → Calls RPC
- `redeem_coupon_atomic()` → Validates time window → ✅ PASS → Creates redemption

---

### Step 6: User Attempts Redemption (Outside Window - Direct API Call)
**Scenario**: Malicious user bypasses frontend, calls API directly at 3:00 PM on Monday

**Expected Result**:
- ✅ Frontend would block (if they used it)
- ✅ **Database function checks time window: ❌ FAIL (3:00 PM is outside 10:00 AM - 2:00 PM)**
- ✅ Returns error: `{"success": false, "error": "This coupon can only be redeemed between 10:00 and 14:00"}`
- ✅ No redemption record created

**Code Path**: 
- `redeem_coupon_atomic()` → Validates time window → ❌ FAIL → Returns error

---

### Step 7: User Views Coupons (Recurrence Day - After Window)
**Scenario**: Today is Monday, current time is 3:00 PM, window is 10:00 AM - 2:00 PM

**Expected Result**:
- ✅ Coupon is visible in the list
- ✅ Shows "Today 10AM-2PM" (or "Available Today 10:00 AM - 2:00 PM")
- ✅ Redemption button is **disabled** (outside time window)
- ✅ Tapping shows message: "This coupon can only be redeemed between 10:00 and 14:00"

**Code Path**: 
- `CouponDisplayItem.canRedeem` → Returns `false` (outside window)
- `CouponCard._canRedeem` → Disables button

---

### Step 8: Edge Case - Time Window Spans Midnight
**Scenario**: Recurring coupon with window 10:00 PM - 2:00 AM

**Expected Result**:
- ✅ `_isWithinTimeWindow()` handles midnight crossing correctly
- ✅ Database function handles midnight crossing correctly
- ✅ Redemption allowed between 10:00 PM - 11:59 PM and 12:00 AM - 2:00 AM
- ✅ Redemption blocked between 2:01 AM - 9:59 PM

**Code Path**: 
- Both frontend and backend check: `endMinutes < startMinutes` → Handle as spanning midnight

---

## Testing Checklist

### Database Setup
- [ ] Run `database/add_recurring_coupon_time_columns.sql` in Supabase SQL Editor
- [ ] Run updated `database/setup_coupon_redemption.sql` in Supabase SQL Editor (to update `redeem_coupon_atomic`)
- [ ] Run updated `database/subscription_schema.sql` in Supabase SQL Editor (to update `create_recurring_coupon_instances`)

### Manual Testing
1. **Create Recurring Coupon**
   - [ ] Create weekly recurring coupon for today's day of week
   - [ ] Set time window (e.g., 10:00 AM - 2:00 PM)
   - [ ] Verify `start_time` and `end_time` are saved in database

2. **View on Non-Recurrence Day**
   - [ ] Navigate to coupons list
   - [ ] Verify recurring coupon shows "Available in X days"
   - [ ] Verify redemption button is disabled

3. **View on Recurrence Day - Before Window**
   - [ ] Wait for recurrence day (or manually trigger instance creation)
   - [ ] Check before start_time (e.g., 9:00 AM)
   - [ ] Verify shows "Today 10AM-2PM" (or similar)
   - [ ] Verify redemption button is disabled
   - [ ] Tap coupon → Verify error message shows time window

4. **View on Recurrence Day - Within Window**
   - [ ] Check during time window (e.g., 11:00 AM)
   - [ ] Verify shows "Today 10AM-2PM"
   - [ ] Verify redemption button is enabled
   - [ ] Tap coupon → Verify can proceed to redemption

5. **Redemption - Within Window**
   - [ ] Attempt redemption during time window
   - [ ] Verify redemption succeeds
   - [ ] Verify redemption record created in database

6. **Redemption - Outside Window**
   - [ ] Attempt redemption outside time window (or wait)
   - [ ] Verify frontend blocks redemption
   - [ ] If bypassing frontend, verify database function blocks redemption

7. **Edge Case - Midnight Spanning**
   - [ ] Create recurring coupon with window 22:00 - 02:00
   - [ ] Test redemption at 23:00 → Should succeed
   - [ ] Test redemption at 01:00 → Should succeed
   - [ ] Test redemption at 15:00 → Should fail

## Code Files Modified

1. ✅ `lib/models/recurring_coupon.dart` - Added startTime/endTime fields
2. ✅ `lib/models/coupon_display_item.dart` - Added time window logic
3. ✅ `lib/widgets/user/coupon_card.dart` - Updated display logic
4. ✅ `database/add_recurring_coupon_time_columns.sql` - Migration file
5. ✅ `database/setup_coupon_redemption.sql` - Updated redemption function
6. ✅ `database/subscription_schema.sql` - Updated instance creation function

## Security Considerations

✅ **Frontend Validation**: Prevents UI interaction outside time window
✅ **Backend Validation**: Database function enforces time window (prevents API bypass)
✅ **Atomic Operations**: Redemption function uses transactions and row locking
✅ **Time Zone Handling**: Uses database server time (CURRENT_TIME) for consistency

## Known Limitations

1. **Time Zone**: Currently uses database server time zone. If restaurants/users are in different time zones, this may need adjustment.
2. **Instance Duration**: Coupon instances are created for `duration_days` (typically 1 day). After the first day, the coupon remains active but time window check still applies daily.

## Next Steps

1. Run database migrations in Supabase
2. Test the complete flow manually
3. Consider adding time zone support if needed
4. Add automated tests for time window validation


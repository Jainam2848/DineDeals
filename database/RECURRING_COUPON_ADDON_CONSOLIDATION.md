# Recurring Coupon Addon Database Consolidation

## Summary
This document summarizes the consolidation and updates made to database files to support recurring coupon addons for both basic and premium subscriptions, removing the featured restaurant requirement.

## Changes Made

### 1. Main Schema Files Updated

#### `subscription_schema.sql`
- **Updated `can_create_recurring_coupon` function:**
  - Removed featured restaurant check (`v_is_featured` variable and logic)
  - Now only checks for subscription and addon
  - Basic plan: 0 base limit, but can use addon
  - Premium plan: 3 base limit, can also use addon

- **Updated `create_recurring_coupon_instances` function:**
  - Changed from checking only premium plan to checking premium OR addon
  - Added `v_has_addon` variable to check for recurring coupons addon
  - Allows coupon instance creation for restaurants with addon (basic or premium)

- **Updated SELECT RLS policy for recurring_coupons:**
  - Removed featured restaurant check
  - Added check for active subscriptions with recurring coupons addon
  - Now allows viewing coupons from:
    1. Premium subscriptions (active/trialing)
    2. Any subscription with recurring coupons addon (basic or premium)
    3. Canceled premium subscriptions still within billing period

#### `subscription_enforcement_schema.sql`
- **Updated INSERT RLS policy for recurring_coupons:**
  - Removed featured restaurant check (`r.is_featured = true`)
  - Now allows creation for:
    1. Premium subscriptions (active/trialing)
    2. Any subscription with recurring coupons addon (basic or premium)

- **Updated `validate_subscription_for_recurring_coupon` trigger function:**
  - Already had correct error messages
  - No changes needed (uses `can_create_recurring_coupon` which was updated)

### 2. Fix Files Updated

#### `fix_addon_recurring_coupon_access.sql`
- **Consolidated all fixes into one comprehensive migration file:**
  - Updated INSERT RLS policy (removed featured check, added addon support)
  - Updated SELECT RLS policy (removed featured check, added addon support)
  - Updated `validate_subscription_for_recurring_coupon` function
  - Updated `can_create_recurring_coupon` function (removed featured check)
  - Added note that this is for migration purposes only

#### `fix_premium_recurring_coupon_creation.sql`
- **Marked as DEPRECATED:**
  - Superseded by `fix_addon_recurring_coupon_access.sql`
  - Kept for historical reference only

#### `fix_recurring_coupons_rls_viewing.sql`
- **Updated SELECT RLS policy:**
  - Removed featured restaurant check
  - Added check for active subscriptions with recurring coupons addon
  - Now consistent with main schema files

### 3. Duplicate Files Removed

#### `fix_recurring_coupons_rls.sql`
- **DELETED:** Duplicate of `fix_recurring_coupons_rls_viewing.sql`
- Functionality consolidated into main files

## Database Functions Summary

### `can_create_recurring_coupon(p_restaurant_id UUID)`
**Returns:** JSON with `can_create`, `reason`, `limit`, `used`, `remaining`

**Logic:**
1. Checks for active subscription
2. Sets base limit: Basic = 0, Premium = 3
3. Adds addon quantity to total limit
4. For basic plan without addon: returns `can_create: false` with reason `plan_limit`
5. Checks current active recurring coupons against total limit

**No longer checks:** Featured restaurant status

### `validate_subscription_for_recurring_coupon()`
**Trigger function** that runs before INSERT on `recurring_coupons`

**Logic:**
- Calls `can_create_recurring_coupon` function
- Raises exception with user-friendly message if creation not allowed
- Error messages:
  - `no_subscription`: "Restaurant must have an active subscription..."
  - `plan_limit`: "Your current plan does not support recurring coupons. Add recurring coupon slots or upgrade to Premium."
  - `limit_reached`: "You have reached your recurring coupon limit..."

### `create_recurring_coupon_instances()`
**Function** that creates coupon instances from recurring coupon templates

**Updated Logic:**
- Checks for subscription
- Checks if restaurant has premium plan OR has recurring coupons addon
- Deactivates template if neither condition is met
- Creates coupon instances for restaurants with premium OR addon

## RLS Policies Summary

### INSERT Policy: "Restaurant owners can create recurring coupons with subscription"
**Allows creation if:**
1. Restaurant has active premium subscription (active/trialing), OR
2. Restaurant has active subscription with recurring coupons addon (basic or premium)

**No longer requires:** Featured restaurant status

### SELECT Policy: "Users can view recurring coupons from premium restaurants"
**Allows viewing if:**
1. Recurring coupon is active, AND
2. Restaurant has active premium subscription (active/trialing), OR
3. Restaurant has active subscription with recurring coupons addon (basic or premium), OR
4. Restaurant has canceled premium subscription still within billing period

**No longer requires:** Featured restaurant status

## Migration Instructions

### For New Databases
Run the main schema files in order:
1. `subscription_schema.sql`
2. `subscription_enforcement_schema.sql`

### For Existing Databases
Run the consolidated fix file:
- `fix_addon_recurring_coupon_access.sql`

This file contains all necessary updates to:
- RLS policies (INSERT and SELECT)
- Database functions (`can_create_recurring_coupon`, `validate_subscription_for_recurring_coupon`)
- Ensures consistency with main schema files

## Verification

After applying changes, verify:

1. **RLS Policies:**
   ```sql
   SELECT * FROM pg_policies WHERE tablename = 'recurring_coupons';
   ```

2. **Function exists:**
   ```sql
   SELECT proname FROM pg_proc WHERE proname = 'can_create_recurring_coupon';
   ```

3. **Test with basic plan + addon:**
   ```sql
   SELECT can_create_recurring_coupon('restaurant_id_here');
   -- Should return can_create: true if they have addon
   ```

4. **Test with premium plan:**
   ```sql
   SELECT can_create_recurring_coupon('restaurant_id_here');
   -- Should return can_create: true (has 3 base limit)
   ```

## Key Points

✅ **Basic plan users** can now add recurring coupons addon and create recurring coupons
✅ **Premium plan users** can create recurring coupons (3 base) and can also add addon for more
✅ **Featured restaurant status** is no longer required for recurring coupon creation
✅ **All database files** are now consistent with these changes
✅ **Duplicate files** have been removed or marked as deprecated
✅ **Migration file** (`fix_addon_recurring_coupon_access.sql`) contains all fixes in one place

## Files Status

| File | Status | Notes |
|------|--------|-------|
| `subscription_schema.sql` | ✅ Updated | Main schema, all changes applied |
| `subscription_enforcement_schema.sql` | ✅ Updated | RLS policies updated |
| `fix_addon_recurring_coupon_access.sql` | ✅ Updated | Consolidated migration file |
| `fix_premium_recurring_coupon_creation.sql` | ⚠️ Deprecated | Kept for reference only |
| `fix_recurring_coupons_rls_viewing.sql` | ✅ Updated | SELECT policy updated |
| `fix_recurring_coupons_rls.sql` | ❌ Deleted | Duplicate removed |


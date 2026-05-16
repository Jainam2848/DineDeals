-- ============================================
-- FIX: Update RLS Policy for Viewing Recurring Coupons
-- ============================================
-- This policy allows users to view active recurring coupons from:
-- 1. Restaurants with active premium subscriptions (active or trialing)
-- 2. Restaurants with canceled subscriptions that are still within their billing period
-- 3. Restaurants with active subscriptions with recurring coupons addon (basic or premium)
-- ============================================

-- Drop existing policy
DROP POLICY IF EXISTS "Users can view recurring coupons from premium restaurants" ON recurring_coupons;

-- Create updated policy that allows viewing from:
-- - Active premium subscriptions (plan_type = 'premium' AND status IN ('active', 'trialing'))
-- - Active subscriptions with recurring coupons addon (basic or premium)
-- - Canceled subscriptions still within billing period (cancel_at_period_end = true AND current_period_end > NOW())
-- AND the recurring coupon must be active (is_active = true)
CREATE POLICY "Users can view recurring coupons from premium restaurants"
  ON recurring_coupons FOR SELECT
  USING (
    is_active = true AND (
      -- Allow if restaurant has active premium subscription
      EXISTS (
        SELECT 1 
        FROM restaurants r
        INNER JOIN subscriptions s ON s.restaurant_id = r.id
        WHERE r.id = recurring_coupons.restaurant_id
          AND s.plan_type = 'premium'
          AND s.status IN ('active', 'trialing')
      )
      OR
      -- OR has active subscription with recurring coupons addon (basic or premium)
      EXISTS (
        SELECT 1 
        FROM restaurants r
        INNER JOIN subscriptions s ON s.restaurant_id = r.id
        INNER JOIN subscription_addons sa ON sa.subscription_id = s.id
        WHERE r.id = recurring_coupons.restaurant_id
          AND s.status IN ('active', 'trialing')
          AND sa.addon_type = 'recurring_coupons'
          AND (sa.cancel_at_period_end = false OR sa.cancel_at_period_end IS NULL)
      )
      OR
      -- OR if restaurant has canceled premium subscription still within billing period
      EXISTS (
        SELECT 1 
        FROM restaurants r
        INNER JOIN subscriptions s ON s.restaurant_id = r.id
        WHERE r.id = recurring_coupons.restaurant_id
          AND s.plan_type = 'premium'
          AND s.status = 'canceled'
          AND s.cancel_at_period_end = true
          AND s.current_period_end IS NOT NULL
          AND s.current_period_end > NOW()
      )
    )
  );

-- ============================================
-- VERIFICATION
-- ============================================
-- After running this, verify the policy exists:
-- SELECT * FROM pg_policies WHERE tablename = 'recurring_coupons';
-- 
-- Test query to see which recurring coupons are visible:
-- SELECT 
--   rc.id,
--   rc.restaurant_id,
--   rc.is_active,
--   r.name as restaurant_name,
--   sa.addon_type as addon_type,
--   s.plan_type,
--   s.status as subscription_status,
--   s.cancel_at_period_end,
--   s.current_period_end
-- FROM recurring_coupons rc
-- LEFT JOIN restaurants r ON r.id = rc.restaurant_id
-- LEFT JOIN subscriptions s ON s.restaurant_id = r.id 
--   AND s.status IN ('active', 'trialing', 'canceled')
-- WHERE rc.is_active = true
-- ORDER BY rc.created_at DESC;
-- ============================================


-- ============================================
-- FIX: Allow Addon Users to Create Recurring Coupons
-- ============================================
-- This fix updates RLS policies and database functions to allow
-- restaurants with recurring coupon addons (basic or premium) to create recurring coupons
-- REMOVED: Featured restaurant requirement
-- ============================================
-- NOTE: This file is for migration purposes only.
-- The main schema files (subscription_schema.sql and subscription_enforcement_schema.sql)
-- have been updated with these changes. Run this only if you need to apply the fix
-- to an existing database without re-running the full schema.
-- ============================================

-- 1. Update RLS policy for INSERT (allows addon users)
DROP POLICY IF EXISTS "Restaurant owners can create recurring coupons with subscription" ON recurring_coupons;
CREATE POLICY "Restaurant owners can create recurring coupons with subscription"
  ON recurring_coupons FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM restaurants r
      WHERE r.id = recurring_coupons.restaurant_id
      AND r.owner_id = auth.uid()
      AND (
        -- Has active premium subscription
        EXISTS (
          SELECT 1 FROM subscriptions s
          WHERE s.restaurant_id = r.id
          AND s.plan_type = 'premium'
          AND s.status IN ('active', 'trialing')
        )
        OR
        -- OR has active subscription with recurring coupons addon (basic or premium)
        EXISTS (
          SELECT 1 FROM subscriptions s
          INNER JOIN subscription_addons sa ON sa.subscription_id = s.id
          WHERE s.restaurant_id = r.id
          AND s.status IN ('active', 'trialing')
          AND sa.addon_type = 'recurring_coupons'
          AND (sa.cancel_at_period_end = false OR sa.cancel_at_period_end IS NULL)
        )
      )
    )
  );

-- 2. Update RLS policy for SELECT (allows viewing addon users' coupons)
DROP POLICY IF EXISTS "Users can view recurring coupons from premium restaurants" ON recurring_coupons;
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

-- 3. Update trigger function error messages
CREATE OR REPLACE FUNCTION validate_subscription_for_recurring_coupon()
RETURNS TRIGGER AS $$
DECLARE
  v_limit_info JSON;
BEGIN
  -- Check recurring coupon limit (includes subscription check and addon check)
  SELECT can_create_recurring_coupon(NEW.restaurant_id) INTO v_limit_info;
  
  IF (v_limit_info->>'can_create')::BOOLEAN = false THEN
    RAISE EXCEPTION 'Subscription required: %', 
      CASE 
        WHEN (v_limit_info->>'reason') = 'no_subscription' THEN
          'Restaurant must have an active subscription to create recurring coupons.'
        WHEN (v_limit_info->>'reason') = 'plan_limit' THEN
          'Your current plan does not support recurring coupons. Add recurring coupon slots or upgrade to Premium.'
        ELSE
          'You have reached your recurring coupon limit. Remove an existing one or add more slots.'
      END;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 4. Update can_create_recurring_coupon function (removed featured restaurant check)
CREATE OR REPLACE FUNCTION can_create_recurring_coupon(p_restaurant_id UUID)
RETURNS JSON AS $$
DECLARE
  v_subscription RECORD;
  v_plan_type TEXT;
  v_base_limit INT;
  v_addon_quantity INT;
  v_total_limit INT;
  v_active_recurring INT;
  v_remaining INT;
  v_result JSON;
BEGIN
  -- Get active subscription
  SELECT * INTO v_subscription
  FROM get_active_subscription(p_restaurant_id)
  LIMIT 1;
  
  -- Check subscription
  IF v_subscription IS NULL THEN
    -- No subscription: cannot create recurring coupons
    RETURN json_build_object(
      'can_create', false,
      'reason', 'no_subscription',
      'limit', 0,
      'used', 0,
      'remaining', 0
    );
  END IF;
  
  v_plan_type := v_subscription.plan_type;
  
  -- Basic plan: 0 base recurring coupons (but can use addon)
  IF v_plan_type = 'basic' THEN
    v_base_limit := 0;
  ELSE
    -- Premium plan: 3 base recurring coupons
    v_base_limit := 3;
  END IF;
  
  -- Check for addon (exclude addons scheduled for cancellation)
  v_addon_quantity := 0;
  SELECT COALESCE(SUM(quantity), 0) INTO v_addon_quantity
  FROM subscription_addons
  WHERE subscription_id = v_subscription.id
    AND addon_type = 'recurring_coupons'
    AND (cancel_at_period_end = false OR cancel_at_period_end IS NULL);
  
  v_total_limit := v_base_limit + v_addon_quantity;
  
  -- For basic plan without addon, return early with appropriate message
  IF v_plan_type = 'basic' AND v_addon_quantity = 0 THEN
    RETURN json_build_object(
      'can_create', false,
      'reason', 'plan_limit',
      'limit', 0,
      'used', 0,
      'remaining', 0,
      'message', 'Basic plan requires recurring coupons addon to create recurring coupons'
    );
  END IF;
  
  -- Count active recurring coupons
  SELECT COUNT(*) INTO v_active_recurring
  FROM recurring_coupons
  WHERE restaurant_id = p_restaurant_id
    AND is_active = true;
  
  v_remaining := GREATEST(0, v_total_limit - v_active_recurring);
  
  RETURN json_build_object(
    'can_create', v_remaining > 0,
    'reason', CASE WHEN v_remaining > 0 THEN 'ok' ELSE 'limit_reached' END,
    'limit', v_total_limit,
    'used', v_active_recurring,
    'remaining', v_remaining
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- VERIFICATION
-- ============================================
-- After running this, test with:
-- 
-- 1. Check if restaurant with addon can create:
-- SELECT can_create_recurring_coupon('restaurant_id_here');
-- 
-- 2. Verify RLS policy exists and allows addons:
-- SELECT * FROM pg_policies WHERE tablename = 'recurring_coupons';
-- 
-- 3. Test with a basic plan user who has addon:
-- -- Should return can_create: true if they have addon
-- ============================================


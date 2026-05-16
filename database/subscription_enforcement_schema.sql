-- ============================================
-- SUBSCRIPTION ENFORCEMENT SCHEMA
-- ============================================
-- This file contains database-level enforcement
-- for subscription requirements
-- Run this AFTER subscription_schema.sql
-- ============================================

-- ============================================
-- SECTION 1: ENFORCEMENT FUNCTIONS
-- ============================================
-- Note: subscription_config table is created in subscription_schema.sql

-- Function to check if restaurant has active subscription
CREATE OR REPLACE FUNCTION has_active_subscription(p_restaurant_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
  v_subscription RECORD;
BEGIN
  SELECT * INTO v_subscription
  FROM get_active_subscription(p_restaurant_id)
  LIMIT 1;
  
  RETURN v_subscription IS NOT NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to validate subscription before coupon creation
CREATE OR REPLACE FUNCTION validate_subscription_for_coupon()
RETURNS TRIGGER AS $$
DECLARE
  v_has_subscription BOOLEAN;
  v_limit_info JSON;
BEGIN
  -- Check if restaurant has active subscription
  SELECT has_active_subscription(NEW.restaurant_id) INTO v_has_subscription;
  
  IF NOT v_has_subscription THEN
    RAISE EXCEPTION 'Subscription required: Restaurant must have an active subscription to create coupons. Please subscribe to a plan.';
  END IF;
  
  -- Additional check using the limit function
  SELECT check_coupon_creation_limit(NEW.restaurant_id) INTO v_limit_info;
  
  -- Check if coupon creation is allowed based on limits
  IF (v_limit_info->>'can_create')::BOOLEAN = false THEN
    RAISE EXCEPTION 'Coupon limit reached: You have reached your coupon creation limit. Please wait or upgrade your plan.';
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Function to validate subscription before restaurant creation
-- Note: This is a soft check - we allow restaurant creation but require subscription for features
CREATE OR REPLACE FUNCTION validate_subscription_for_restaurant_features()
RETURNS TRIGGER AS $$
BEGIN
  -- Restaurant can be created without subscription
  -- But features will be blocked at application level
  -- This trigger is for future use if we want to enforce at DB level
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Function to validate subscription before recurring coupon creation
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

-- ============================================
-- SECTION 2: TRIGGERS
-- ============================================

-- Trigger to enforce subscription before coupon creation
DROP TRIGGER IF EXISTS trigger_validate_subscription_before_coupon_insert ON coupons;
CREATE TRIGGER trigger_validate_subscription_before_coupon_insert
  BEFORE INSERT ON coupons
  FOR EACH ROW
  EXECUTE FUNCTION validate_subscription_for_coupon();

-- Trigger to enforce subscription before recurring coupon creation
DROP TRIGGER IF EXISTS trigger_validate_subscription_before_recurring_coupon_insert ON recurring_coupons;
CREATE TRIGGER trigger_validate_subscription_before_recurring_coupon_insert
  BEFORE INSERT ON recurring_coupons
  FOR EACH ROW
  EXECUTE FUNCTION validate_subscription_for_recurring_coupon();

-- ============================================
-- SECTION 3: ENHANCED RLS POLICIES
-- ============================================
-- NOTE: These policies enforce subscription requirements at the database level.
-- If you have existing policies that allow coupon creation without subscription,
-- you may need to drop them first or modify them to include subscription checks.
-- ============================================

-- Enhanced RLS policy for coupon creation
-- Only allow coupon creation if restaurant has active subscription
-- This policy works in conjunction with the trigger for double enforcement
DROP POLICY IF EXISTS "Restaurant owners can create coupons with subscription" ON coupons;
CREATE POLICY "Restaurant owners can create coupons with subscription"
  ON coupons FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM restaurants
      WHERE restaurants.id = coupons.restaurant_id
      AND restaurants.owner_id = auth.uid()
      AND has_active_subscription(restaurants.id) = true
    )
  );

-- Enhanced RLS policy for recurring coupon creation
-- Allow recurring coupon creation if restaurant has:
-- 1. Active premium subscription, OR
-- 2. Active subscription with recurring coupons addon (basic or premium)
-- This policy works in conjunction with the trigger for double enforcement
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

-- Note: Restaurant UPDATE RLS policy with subscription requirement is now in subscription_schema.sql
-- This ensures all subscription-related changes are in one place

-- ============================================
-- SECTION 4: SUBSCRIPTION STATUS VIEW
-- ============================================

-- View to get subscription status for restaurants
CREATE OR REPLACE VIEW restaurant_subscription_status AS
SELECT 
  r.id AS restaurant_id,
  r.owner_id,
  r.name AS restaurant_name,
  latest_sub.id AS subscription_id,
  latest_sub.plan_type,
  latest_sub.status,
  latest_sub.current_period_start,
  latest_sub.current_period_end,
  latest_sub.cancel_at_period_end,
  CASE 
    WHEN latest_sub.status IN ('active', 'trialing') THEN true
    ELSE false
  END AS has_active_subscription,
  CASE 
    WHEN latest_sub.status = 'past_due' THEN true
    ELSE false
  END AS is_past_due,
  CASE 
    WHEN latest_sub.current_period_end IS NOT NULL 
      AND latest_sub.current_period_end < NOW() 
      AND latest_sub.status NOT IN ('active', 'trialing') THEN true
    ELSE false
  END AS is_expired,
  CASE 
    WHEN latest_sub.current_period_end IS NOT NULL
      AND latest_sub.current_period_end < NOW() + INTERVAL '7 days' 
      AND latest_sub.status IN ('active', 'trialing') 
      AND COALESCE(latest_sub.cancel_at_period_end, false) = false THEN true
    ELSE false
  END AS expires_soon
FROM restaurants r
LEFT JOIN LATERAL (
  SELECT * FROM subscriptions
  WHERE restaurant_id = r.id
    AND status IN ('active', 'trialing', 'past_due', 'canceled', 'unpaid')
  ORDER BY created_at DESC
  LIMIT 1
) latest_sub ON true;

-- Grant access to restaurant owners
GRANT SELECT ON restaurant_subscription_status TO authenticated;

-- ============================================
-- SECTION 5: HELPER FUNCTIONS FOR CLIENT
-- ============================================

-- Function to get subscription status for current user's restaurant
CREATE OR REPLACE FUNCTION get_my_restaurant_subscription_status()
RETURNS TABLE (
  restaurant_id UUID,
  subscription_id UUID,
  plan_type TEXT,
  status TEXT,
  current_period_start TIMESTAMPTZ,
  current_period_end TIMESTAMPTZ,
  cancel_at_period_end BOOLEAN,
  has_active_subscription BOOLEAN,
  is_past_due BOOLEAN,
  is_expired BOOLEAN,
  expires_soon BOOLEAN
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    rss.restaurant_id,
    rss.subscription_id,
    rss.plan_type,
    rss.status,
    rss.current_period_start,
    rss.current_period_end,
    rss.cancel_at_period_end,
    rss.has_active_subscription,
    rss.is_past_due,
    rss.is_expired,
    rss.expires_soon
  FROM restaurant_subscription_status rss
  WHERE rss.owner_id = auth.uid()
  LIMIT 1;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to check if restaurant can perform actions (has active subscription)
CREATE OR REPLACE FUNCTION can_restaurant_perform_actions(p_restaurant_id UUID)
RETURNS JSON AS $$
DECLARE
  v_status RECORD;
  v_grace_period_days INT; -- Grace period from config table
  v_can_perform BOOLEAN := false;
  v_reason TEXT;
BEGIN
  -- Get grace period from config table (Fix #6)
  v_grace_period_days := get_grace_period_days();
  SELECT * INTO v_status
  FROM restaurant_subscription_status
  WHERE restaurant_id = p_restaurant_id
  LIMIT 1;
  
  IF v_status IS NULL THEN
    RETURN json_build_object(
      'has_active_subscription', false,
      'can_perform_actions', false,
      'reason', 'no_restaurant',
      'message', 'Restaurant not found'
    );
  END IF;
  
  -- Check if has active subscription (active or trialing)
  IF v_status.has_active_subscription THEN
    v_can_perform := true;
    v_reason := 'active';
  -- Fix #24: Check if past_due and within grace period
  -- Enhanced NULL check and timezone handling
  ELSIF v_status.is_past_due AND v_status.current_period_end IS NOT NULL THEN
    -- Fix #24: Verify current_period_end is valid timestamp before calculation
    -- Use AT TIME ZONE 'UTC' to ensure consistent timezone handling
    IF (v_status.current_period_end AT TIME ZONE 'UTC') + (v_grace_period_days || ' days')::INTERVAL >= (NOW() AT TIME ZONE 'UTC') THEN
      v_can_perform := true;
      v_reason := 'past_due_grace_period';
    ELSE
      v_can_perform := false;
      v_reason := 'past_due_expired_grace';
    END IF;
  -- Fix #24: Check if canceled but still within period
  -- Enhanced NULL check and timezone handling
  ELSIF v_status.status = 'canceled' AND v_status.current_period_end IS NOT NULL THEN
    -- Fix #24: Use AT TIME ZONE 'UTC' for consistent timezone comparison
    IF (v_status.current_period_end AT TIME ZONE 'UTC') > (NOW() AT TIME ZONE 'UTC') THEN
      v_can_perform := true;
      v_reason := 'canceled_but_active_period';
    ELSE
      v_can_perform := false;
      v_reason := 'canceled_and_expired';
    END IF;
  -- No subscription or expired
  ELSE
    v_can_perform := false;
    v_reason := COALESCE(v_status.status, 'no_subscription');
  END IF;
  
  RETURN json_build_object(
    'has_active_subscription', v_status.has_active_subscription,
    'can_perform_actions', v_can_perform,
    'reason', v_reason,
    'plan_type', v_status.plan_type,
    'status', v_status.status,
    'expires_soon', v_status.expires_soon,
    'current_period_end', v_status.current_period_end,
    'is_past_due', v_status.is_past_due,
    'is_expired', v_status.is_expired
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- SECTION 6: GRACE PERIOD LOGIC
-- ============================================

-- Function to check if subscription is in grace period
CREATE OR REPLACE FUNCTION is_subscription_in_grace_period(p_restaurant_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
  v_subscription RECORD;
  v_grace_period_days INT; -- Grace period from config table (Fix #6)
BEGIN
  -- Get grace period from config table
  v_grace_period_days := get_grace_period_days();
  SELECT * INTO v_subscription
  FROM subscriptions
  WHERE restaurant_id = p_restaurant_id
    AND status IN ('past_due', 'unpaid')
  ORDER BY created_at DESC
  LIMIT 1;
  
  IF v_subscription IS NULL THEN
    RETURN false;
  END IF;
  
  -- Check if within grace period (7 days after period end)
  IF v_subscription.current_period_end IS NOT NULL THEN
    RETURN v_subscription.current_period_end + (v_grace_period_days || ' days')::INTERVAL >= NOW();
  END IF;
  
  RETURN false;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- SECTION 7: AUTOMATIC FEATURE DEACTIVATION
-- ============================================

-- Function to deactivate coupons when subscription expires
-- This should be called by a scheduled job or webhook
CREATE OR REPLACE FUNCTION deactivate_coupons_for_expired_subscription()
RETURNS void AS $$
BEGIN
  -- Deactivate coupons for restaurants without active subscriptions
  UPDATE coupons
  SET is_active = false
  WHERE is_active = true
    AND restaurant_id IN (
      SELECT restaurant_id
      FROM restaurant_subscription_status
      WHERE has_active_subscription = false
        AND is_expired = true
        AND is_subscription_in_grace_period(restaurant_id) = false
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- SECTION 8: COMMENTS
-- ============================================

COMMENT ON FUNCTION has_active_subscription(UUID) IS 
  'Checks if a restaurant has an active subscription';

COMMENT ON FUNCTION validate_subscription_for_coupon() IS 
  'Trigger function to validate subscription before coupon creation';

COMMENT ON FUNCTION validate_subscription_for_recurring_coupon() IS 
  'Trigger function to validate subscription before recurring coupon creation';

COMMENT ON VIEW restaurant_subscription_status IS 
  'View showing subscription status for all restaurants';

COMMENT ON FUNCTION get_my_restaurant_subscription_status() IS 
  'Returns subscription status for the current user''s restaurant';

COMMENT ON FUNCTION can_restaurant_perform_actions(UUID) IS 
  'Checks if a restaurant can perform actions (has active subscription)';

COMMENT ON FUNCTION is_subscription_in_grace_period(UUID) IS 
  'Checks if subscription is within grace period (7 days after expiration)';

COMMENT ON FUNCTION deactivate_coupons_for_expired_subscription() IS 
  'Deactivates coupons for restaurants with expired subscriptions (call via scheduled job)';



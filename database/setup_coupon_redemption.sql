-- ============================================
-- COUPON REDEMPTION SETUP
-- ============================================
-- This file sets up the complete coupon redemption system:
-- 1. Creates the atomic redemption function (if not exists)
-- 2. Adds unique constraint to prevent duplicate redemptions
-- 
-- Run this file ONCE in Supabase SQL Editor
-- Both parts are idempotent (safe to run multiple times)

-- ============================================
-- PART 1: ATOMIC REDEMPTION FUNCTION
-- ============================================
-- This function ensures coupon redemption is atomic and prevents race conditions
-- It checks total_limit, verifies user hasn't redeemed, and inserts redemption in one transaction

CREATE OR REPLACE FUNCTION redeem_coupon_atomic(
  p_coupon_id UUID,
  p_user_id UUID,
  p_method TEXT DEFAULT 'code'
)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_coupon RECORD;
  v_already_redeemed BOOLEAN;
  v_result JSON;
  v_recurring_template RECORD;
  v_current_time TIME;
  v_start_time TIME;
  v_end_time TIME;
  v_current_minutes INT;
  v_start_minutes INT;
  v_end_minutes INT;
BEGIN
  -- Lock the coupon row to prevent concurrent modifications
  SELECT * INTO v_coupon
  FROM coupons
  WHERE id = p_coupon_id
  FOR UPDATE;
  
  -- Check if coupon exists
  IF NOT FOUND THEN
    RETURN json_build_object(
      'success', false,
      'error', 'Coupon not found'
    );
  END IF;
  
  -- Check if coupon is active
  IF NOT v_coupon.is_active THEN
    RETURN json_build_object(
      'success', false,
      'error', 'This coupon is no longer active'
    );
  END IF;
  
  -- Check if coupon has reached its usage limit
  IF v_coupon.total_limit IS NOT NULL AND (v_coupon.used_count >= v_coupon.total_limit) THEN
    RETURN json_build_object(
      'success', false,
      'error', 'This coupon has reached its redemption limit'
    );
  END IF;
  
  -- Check if user has already redeemed this coupon
  SELECT EXISTS(
    SELECT 1
    FROM coupon_redemptions
    WHERE coupon_id = p_coupon_id
      AND user_id = p_user_id
  ) INTO v_already_redeemed;
  
  IF v_already_redeemed THEN
    RETURN json_build_object(
      'success', false,
      'error', 'You have already redeemed this coupon'
    );
  END IF;
  
  -- Check time window for recurring coupons
  IF v_coupon.is_recurring AND v_coupon.recurring_coupon_id IS NOT NULL THEN
    -- Get the recurring coupon template to check time window
    SELECT * INTO v_recurring_template
    FROM recurring_coupons
    WHERE id = v_coupon.recurring_coupon_id;
    
    -- If template has time restrictions, validate current time
    IF v_recurring_template.start_time IS NOT NULL AND v_recurring_template.end_time IS NOT NULL THEN
      v_current_time := CURRENT_TIME;
      v_start_time := v_recurring_template.start_time;
      v_end_time := v_recurring_template.end_time;
      
      -- Convert times to minutes for comparison
      v_current_minutes := EXTRACT(HOUR FROM v_current_time)::INT * 60 + EXTRACT(MINUTE FROM v_current_time)::INT;
      v_start_minutes := EXTRACT(HOUR FROM v_start_time)::INT * 60 + EXTRACT(MINUTE FROM v_start_time)::INT;
      v_end_minutes := EXTRACT(HOUR FROM v_end_time)::INT * 60 + EXTRACT(MINUTE FROM v_end_time)::INT;
      
      -- Check if current time is within the window
      -- Handle time window that spans midnight (e.g., 22:00 - 02:00)
      IF v_end_minutes < v_start_minutes THEN
        -- Window spans midnight
        IF NOT (v_current_minutes >= v_start_minutes OR v_current_minutes <= v_end_minutes) THEN
          RETURN json_build_object(
            'success', false,
            'error', 'This coupon can only be redeemed between ' || 
                     TO_CHAR(v_start_time, 'HH24:MI') || ' and ' || 
                     TO_CHAR(v_end_time, 'HH24:MI')
          );
        END IF;
      ELSE
        -- Normal time window (doesn't span midnight)
        IF NOT (v_current_minutes >= v_start_minutes AND v_current_minutes <= v_end_minutes) THEN
          RETURN json_build_object(
            'success', false,
            'error', 'This coupon can only be redeemed between ' || 
                     TO_CHAR(v_start_time, 'HH24:MI') || ' and ' || 
                     TO_CHAR(v_end_time, 'HH24:MI')
          );
        END IF;
      END IF;
    END IF;
  END IF;
  
  -- Insert redemption record
  INSERT INTO coupon_redemptions (
    coupon_id,
    user_id,
    redemption_method,
    redeemed_at
  ) VALUES (
    p_coupon_id,
    p_user_id,
    p_method,
    NOW()
  );
  
  -- Increment used count atomically
  UPDATE coupons
  SET used_count = COALESCE(used_count, 0) + 1
  WHERE id = p_coupon_id;
  
  -- Return success
  RETURN json_build_object(
    'success', true,
    'message', 'Coupon redeemed successfully'
  );
  
EXCEPTION
  WHEN OTHERS THEN
    -- Rollback is automatic in a function
    RETURN json_build_object(
      'success', false,
      'error', 'Failed to redeem coupon: ' || SQLERRM
    );
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION redeem_coupon_atomic(UUID, UUID, TEXT) TO authenticated;

-- Add comment for documentation
COMMENT ON FUNCTION redeem_coupon_atomic IS 
'Atomically redeems a coupon by checking limits, preventing duplicates, and updating counts in a single transaction. Returns JSON with success status and error message if applicable.';

-- ============================================
-- PART 2: UNIQUE CONSTRAINT FOR DUPLICATE PREVENTION
-- ============================================
-- Add unique constraint to prevent duplicate redemptions at database level
-- This provides an extra layer of protection beyond the application logic

DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint 
    WHERE conname = 'unique_user_coupon_redemption'
  ) THEN
    ALTER TABLE coupon_redemptions 
    ADD CONSTRAINT unique_user_coupon_redemption 
    UNIQUE (coupon_id, user_id);
    
    RAISE NOTICE 'Unique constraint added successfully';
  ELSE
    RAISE NOTICE 'Unique constraint already exists';
  END IF;
END $$;

-- Add comment for documentation
COMMENT ON CONSTRAINT unique_user_coupon_redemption ON coupon_redemptions IS 
'Ensures a user can only redeem a specific coupon instance once. Works in conjunction with redeem_coupon_atomic function to prevent duplicate redemptions.';


-- ============================================
-- FIX: Handle missing duration_days in create_recurring_coupon_instances
-- ============================================
-- This fixes the error: record "v_template" has no field "duration_days"
-- by ensuring the function uses COALESCE with a default value

-- First, ensure the column exists (if it doesn't, add it)
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 
    FROM information_schema.columns 
    WHERE table_name = 'recurring_coupons' 
    AND column_name = 'duration_days'
  ) THEN
    ALTER TABLE recurring_coupons 
    ADD COLUMN duration_days INT NOT NULL DEFAULT 7;
    
    -- Update existing rows to have default value
    UPDATE recurring_coupons 
    SET duration_days = 7 
    WHERE duration_days IS NULL;
    
    RAISE NOTICE 'Column duration_days added to recurring_coupons';
  ELSE
    RAISE NOTICE 'Column duration_days already exists';
  END IF;
END $$;

-- Update the function to use COALESCE for safety
CREATE OR REPLACE FUNCTION create_recurring_coupon_instances()
RETURNS TABLE (
  created_count INT,
  template_id UUID,
  coupon_id UUID
) AS $$
DECLARE
  v_template RECORD;
  v_coupon_id UUID;
  v_start_date TIMESTAMPTZ;
  v_end_date TIMESTAMPTZ;
  v_created_count INT := 0;
  v_subscription RECORD;
  v_has_addon BOOLEAN;
  v_duration_days INT;
BEGIN
  -- Find all active recurring coupons that need new instances
  FOR v_template IN
    SELECT *
    FROM recurring_coupons
    WHERE is_active = true
      AND next_creation_date <= NOW()
  LOOP
    -- Verify restaurant still has subscription with recurring coupon access
    SELECT * INTO v_subscription
    FROM get_active_subscription(v_template.restaurant_id)
    LIMIT 1;
    
    -- Check if restaurant can still create recurring coupons (has premium OR has addon)
    IF v_subscription IS NULL THEN
      -- Deactivate the recurring coupon template since no subscription
      UPDATE recurring_coupons
      SET is_active = false,
          updated_at = NOW()
      WHERE id = v_template.id;
      
      RAISE NOTICE 'Skipping recurring coupon % - restaurant has no subscription', v_template.id;
      CONTINUE;
    END IF;
    
    -- Check for recurring coupons addon
    SELECT EXISTS (
      SELECT 1
      FROM subscription_addons
      WHERE subscription_id = v_subscription.id
        AND addon_type = 'recurring_coupons'
        AND cancel_at_period_end = false
    ) INTO v_has_addon;
    
    -- Restaurant must have premium plan OR recurring coupons addon
    IF v_subscription.plan_type != 'premium' AND NOT v_has_addon THEN
      -- Deactivate the recurring coupon template since plan doesn't support it
      UPDATE recurring_coupons
      SET is_active = false,
          updated_at = NOW()
      WHERE id = v_template.id;
      
      RAISE NOTICE 'Skipping recurring coupon % - restaurant does not have premium subscription or addon', v_template.id;
      CONTINUE;
    END IF;
    
    -- Get duration_days with fallback to 7 if NULL or missing
    -- Use COALESCE to handle both NULL values and missing column (for older databases)
    BEGIN
      v_duration_days := COALESCE(v_template.duration_days, 7);
    EXCEPTION
      WHEN OTHERS THEN
        -- If column doesn't exist, use default
        v_duration_days := 7;
    END;
    
    -- Calculate dates
    -- Use start_time from template if available, otherwise use current time
    IF v_template.start_time IS NOT NULL THEN
      -- Combine today's date with the start_time from template
      v_start_date := (CURRENT_DATE + v_template.start_time)::TIMESTAMPTZ;
      
      -- If start_time has already passed today, use it for today
      -- Otherwise, if we're creating early, use the start_time
      IF v_start_date > NOW() THEN
        -- Start time hasn't arrived yet today, use it
        -- (This handles cases where cron runs before start_time)
        NULL; -- Keep v_start_date as calculated above
      ELSE
        -- Start time has passed, use current time (coupon is already active)
        v_start_date := NOW();
      END IF;
    ELSE
      -- No time restriction, start immediately
      v_start_date := NOW();
    END IF;
    
    v_end_date := v_start_date + (v_duration_days || ' days')::INTERVAL;
    
    -- Create new coupon instance from template
    INSERT INTO coupons (
      restaurant_id,
      title,
      description,
      discount_type,
      discount_value,
      start_at,
      end_at,
      image_path,
      total_limit,
      coupon_code,
      is_active,
      is_recurring,
      recurring_coupon_id
    )
    SELECT
      v_template.restaurant_id,
      v_template.template_data->>'title',
      v_template.template_data->>'description',
      v_template.template_data->>'discount_type',
      (v_template.template_data->>'discount_value')::NUMERIC,
      v_start_date,
      v_end_date,
      v_template.template_data->>'image_path',
      CASE 
        WHEN v_template.template_data->>'total_limit' IS NOT NULL 
        THEN (v_template.template_data->>'total_limit')::INT
        ELSE NULL
      END,
      v_template.template_data->>'coupon_code',
      true,
      true,
      v_template.id
    RETURNING id INTO v_coupon_id;
    
    -- Update recurring coupon template
    UPDATE recurring_coupons
    SET 
      coupon_id = v_coupon_id,
      next_creation_date = CASE
        WHEN v_template.recurrence_type = 'weekly' THEN
          -- Next occurrence: same day next week
          (CURRENT_DATE + (7 || ' days')::INTERVAL + v_template.start_time)::TIMESTAMPTZ
        WHEN v_template.recurrence_type = 'monthly' THEN
          -- Next occurrence: same day next month
          (DATE_TRUNC('month', CURRENT_DATE) + INTERVAL '1 month' + 
           ((v_template.recurrence_day - 1) || ' days')::INTERVAL + 
           COALESCE(v_template.start_time, '00:00:00'::TIME))::TIMESTAMPTZ
        ELSE
          -- Fallback: 7 days from now
          NOW() + (7 || ' days')::INTERVAL
      END,
      updated_at = NOW()
    WHERE id = v_template.id;
    
    v_created_count := v_created_count + 1;
    
    -- Return row for this creation
    RETURN QUERY SELECT v_created_count, v_template.id, v_coupon_id;
  END LOOP;
  
  -- If no coupons were created, return empty result
  IF v_created_count = 0 THEN
    RETURN;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


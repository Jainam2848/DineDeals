-- ============================================
-- FIX: Deactivate Recurring Coupons on Plan Downgrade
-- ============================================
-- This ensures that when a subscription downgrades from premium to basic,
-- all recurring coupons are deactivated to enforce plan restrictions

-- Function to deactivate recurring coupons when plan downgrades
CREATE OR REPLACE FUNCTION deactivate_recurring_coupons_on_downgrade()
RETURNS TRIGGER AS $$
BEGIN
  -- Only process UPDATE operations where plan_type changed from premium to basic
  IF TG_OP = 'UPDATE' THEN
    -- Check if downgrading from premium to basic
    IF OLD.plan_type = 'premium' AND NEW.plan_type = 'basic' THEN
      -- Deactivate all active recurring coupons for this restaurant
      UPDATE recurring_coupons
      SET is_active = false,
          updated_at = NOW()
      WHERE restaurant_id = NEW.restaurant_id
        AND is_active = true;
      
      -- Log the deactivation (optional, for audit)
      RAISE NOTICE 'Deactivated recurring coupons for restaurant % due to plan downgrade from premium to basic', NEW.restaurant_id;
    END IF;
  END IF;
  
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger to deactivate recurring coupons on downgrade
DROP TRIGGER IF EXISTS trigger_deactivate_recurring_coupons_on_downgrade ON subscriptions;
CREATE TRIGGER trigger_deactivate_recurring_coupons_on_downgrade
  AFTER UPDATE ON subscriptions
  FOR EACH ROW
  WHEN (OLD.plan_type IS DISTINCT FROM NEW.plan_type)
  EXECUTE FUNCTION deactivate_recurring_coupons_on_downgrade();

-- Also add validation in recurring coupon instance creation function
-- to prevent creating instances if restaurant doesn't have premium plan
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
BEGIN
  -- Find all active recurring coupons that need new instances
  FOR v_template IN
    SELECT *
    FROM recurring_coupons
    WHERE is_active = true
      AND next_creation_date <= NOW()
  LOOP
    -- Verify restaurant still has premium subscription
    -- This prevents creating instances if plan was downgraded
    SELECT * INTO v_subscription
    FROM get_active_subscription(v_template.restaurant_id)
    LIMIT 1;
    
    -- Skip if no subscription or not premium plan
    IF v_subscription IS NULL OR v_subscription.plan_type != 'premium' THEN
      -- Deactivate the recurring coupon template since plan doesn't support it
      UPDATE recurring_coupons
      SET is_active = false,
          updated_at = NOW()
      WHERE id = v_template.id;
      
      RAISE NOTICE 'Skipping recurring coupon % - restaurant does not have premium subscription', v_template.id;
      CONTINUE;
    END IF;
    
    -- Calculate dates based on recurrence day and time window
    -- Get the target date (recurrence day)
    IF v_template.recurrence_type = 'weekly' THEN
      IF EXTRACT(ISODOW FROM NOW()::DATE) = v_template.recurrence_day 
         AND NOW()::TIME < v_template.start_time THEN
        v_target_date := NOW()::DATE;
      ELSE
        v_target_date := (NOW()::DATE + 
          (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + v_template.recurrence_day) % 7 + 
          CASE WHEN (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + v_template.recurrence_day) % 7 = 0 THEN 7 ELSE 0 END
        )::DATE;
      END IF;
    ELSE -- monthly
      IF EXTRACT(DAY FROM NOW()::DATE) = v_template.recurrence_day 
         AND NOW()::TIME < v_template.start_time THEN
        v_target_date := NOW()::DATE;
      ELSE
        v_target_date := LEAST(
          (date_trunc('month', NOW() + INTERVAL '1 month')::DATE + (v_template.recurrence_day - 1) * INTERVAL '1 day')::DATE,
          (date_trunc('month', NOW() + INTERVAL '2 months')::DATE - INTERVAL '1 day')::DATE
        );
      END IF;
    END IF;
    
    v_start_datetime := (v_target_date::DATE + v_template.start_time::TIME)::TIMESTAMPTZ;
    
    IF v_template.end_time < v_template.start_time THEN
      v_end_datetime := ((v_target_date + INTERVAL '1 day')::DATE + v_template.end_time::TIME)::TIMESTAMPTZ;
    ELSE
      v_end_datetime := (v_target_date::DATE + v_template.end_time::TIME)::TIMESTAMPTZ;
    END IF;
    
    v_start_date := v_start_datetime;
    v_end_date := v_end_datetime;
    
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
        WHEN recurrence_type = 'weekly' THEN
          -- Next week on the same day + start_time
          -- Calculate days until next occurrence using ISODOW to match frontend (1-7, Monday-Sunday)
          ((NOW()::DATE + 
           (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + recurrence_day) % 7 + 
           CASE WHEN (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + recurrence_day) % 7 = 0 THEN 7 ELSE 0 END
          )::DATE + start_time::TIME)::TIMESTAMPTZ
        WHEN recurrence_type = 'monthly' THEN
          -- Next month on the same day + start_time
          -- Get first of next month, then add days (clamp to last day of month if needed)
          (LEAST(
            (date_trunc('month', NOW() + INTERVAL '1 month')::DATE + (recurrence_day - 1) * INTERVAL '1 day')::DATE,
            (date_trunc('month', NOW() + INTERVAL '2 months')::DATE - INTERVAL '1 day')::DATE
          ) + start_time::TIME)::TIMESTAMPTZ
        ELSE
          NOW() + start_time::TIME
      END,
      updated_at = NOW()
    WHERE id = v_template.id;
    
    v_created_count := v_created_count + 1;
    
    -- Return the created coupon info
    RETURN QUERY SELECT v_created_count, v_template.id, v_coupon_id;
  END LOOP;
  
  -- If no templates processed, return empty result
  IF v_created_count = 0 THEN
    RETURN QUERY SELECT 0::INT, NULL::UUID, NULL::UUID;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


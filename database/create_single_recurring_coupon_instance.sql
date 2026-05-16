-- ============================================
-- RPC Function: Create single recurring coupon instance on-demand
-- ============================================
-- This function creates a coupon instance for a specific recurring template
-- It's designed to be called by users when they want to redeem a recurring coupon
-- that doesn't have an instance yet for today.
--
-- Security: Uses SECURITY DEFINER to bypass RLS policies
-- ============================================

CREATE OR REPLACE FUNCTION create_single_recurring_coupon_instance(
  p_recurring_coupon_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_template RECORD;
  v_coupon_id UUID;
  v_start_date TIMESTAMPTZ;
  v_end_date TIMESTAMPTZ;
  v_duration_days INT;
  v_today DATE;
BEGIN
  v_today := CURRENT_DATE;
  
  -- Fetch the recurring coupon template
  SELECT * INTO v_template
  FROM recurring_coupons
  WHERE id = p_recurring_coupon_id
    AND is_active = true;
  
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Recurring coupon template not found or inactive';
  END IF;
  
  -- Check if an instance already exists for today
  SELECT id INTO v_coupon_id
  FROM coupons
  WHERE recurring_coupon_id = p_recurring_coupon_id
    AND start_at::date = v_today
  LIMIT 1;
  
  IF v_coupon_id IS NOT NULL THEN
    -- Instance already exists, return it
    RETURN v_coupon_id;
  END IF;
  
  -- Get duration_days with fallback to 7
  v_duration_days := COALESCE(v_template.duration_days, 7);
  
  -- Calculate start and end dates
  IF v_template.start_time IS NOT NULL THEN
    -- Combine today's date with the start_time from template
    v_start_date := (v_today + v_template.start_time)::TIMESTAMPTZ;
    
    -- If start_time has already passed today, use current time
    IF v_start_date < NOW() THEN
      v_start_date := NOW();
    END IF;
  ELSE
    -- No time restriction, start immediately
    v_start_date := NOW();
  END IF;
  
  -- Calculate end_date based on end_time if provided, otherwise use duration_days
  IF v_template.end_time IS NOT NULL THEN
    -- Combine today's date with the end_time from template
    v_end_date := (v_today + v_template.end_time)::TIMESTAMPTZ;
    
    -- If end_time is earlier than start_time (e.g., 19:00 - 02:00), 
    -- it means the end is the next day
    IF v_end_date <= v_start_date THEN
      v_end_date := v_end_date + INTERVAL '1 day';
    END IF;
  ELSE
    -- No end_time specified, use duration_days from start_date
    v_end_date := v_start_date + (v_duration_days || ' days')::INTERVAL;
  END IF;
  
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
        (v_today + INTERVAL '7 days' + COALESCE(v_template.start_time, '00:00:00'::TIME))::TIMESTAMPTZ
      WHEN v_template.recurrence_type = 'monthly' THEN
        -- Next occurrence: same day next month
        (DATE_TRUNC('month', v_today) + INTERVAL '1 month' + 
         ((v_template.recurrence_day - 1) || ' days')::INTERVAL + 
         COALESCE(v_template.start_time, '00:00:00'::TIME))::TIMESTAMPTZ
      ELSE
        -- Fallback: 7 days from now
        NOW() + INTERVAL '7 days'
    END,
    updated_at = NOW()
  WHERE id = p_recurring_coupon_id;
  
  RETURN v_coupon_id;
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION create_single_recurring_coupon_instance(UUID) TO authenticated;


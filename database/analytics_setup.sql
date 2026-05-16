-- ============================================
-- ANALYTICS SETUP FOR PREMIUM SUBSCRIBERS
-- ============================================
-- This file sets up analytics tracking for premium restaurant subscribers
-- Run this in Supabase SQL Editor after master_setup.sql

-- ============================================
-- SECTION 1: COUPON VIEWS TABLE
-- ============================================
-- Tracks when users view coupons (for analytics)

CREATE TABLE IF NOT EXISTS coupon_views (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  coupon_id UUID REFERENCES coupons(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users, -- NULL for anonymous views
  viewed_at TIMESTAMPTZ DEFAULT NOW(),
  view_source TEXT DEFAULT 'unknown' -- 'home', 'search', 'restaurant', 'saved', 'notification', etc.
);

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_coupon_views_coupon_id ON coupon_views(coupon_id);
CREATE INDEX IF NOT EXISTS idx_coupon_views_viewed_at ON coupon_views(viewed_at DESC);
CREATE INDEX IF NOT EXISTS idx_coupon_views_user_id ON coupon_views(user_id) WHERE user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_coupon_views_coupon_viewed ON coupon_views(coupon_id, viewed_at DESC);

-- Enable RLS
ALTER TABLE coupon_views ENABLE ROW LEVEL SECURITY;

-- RLS Policies for coupon_views
-- Drop existing policies if they exist (for idempotency)
DROP POLICY IF EXISTS "Anyone can track coupon views" ON coupon_views;
DROP POLICY IF EXISTS "Restaurant owners can view their coupon analytics" ON coupon_views;

-- Anyone can insert views (for tracking)
CREATE POLICY "Anyone can track coupon views"
  ON coupon_views FOR INSERT
  TO authenticated, anon
  WITH CHECK (true);

-- Restaurant owners can view analytics for their coupons
CREATE POLICY "Restaurant owners can view their coupon analytics"
  ON coupon_views FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM coupons c
      JOIN restaurants r ON c.restaurant_id = r.id
      WHERE c.id = coupon_views.coupon_id
        AND r.owner_id = auth.uid()
    )
  );

-- ============================================
-- SECTION 2: ANALYTICS FUNCTIONS
-- ============================================

-- Drop existing functions if they exist (to allow return type changes)
DROP FUNCTION IF EXISTS get_redemptions_over_time(UUID, TEXT);
DROP FUNCTION IF EXISTS get_coupon_views_over_time(UUID, TEXT);

-- Get redemptions over time (day/week/month)
-- For 'day' period: groups by hour
-- For 'week'/'month' periods: groups by day
CREATE OR REPLACE FUNCTION get_redemptions_over_time(
  p_restaurant_id UUID,
  p_period TEXT DEFAULT 'month'
)
RETURNS TABLE (
  date TIMESTAMPTZ,
  redemptions INT
) AS $$
DECLARE
  v_start_date TIMESTAMPTZ;
BEGIN
  -- Calculate start date based on period
  CASE p_period
    WHEN 'day' THEN v_start_date := NOW() - INTERVAL '1 day';
    WHEN 'week' THEN v_start_date := NOW() - INTERVAL '7 days';
    WHEN 'month' THEN v_start_date := NOW() - INTERVAL '30 days';
    ELSE v_start_date := NOW() - INTERVAL '30 days';
  END CASE;

  RETURN QUERY
  SELECT 
    CASE 
      WHEN p_period = 'day' THEN DATE_TRUNC('hour', cr.redeemed_at)
      ELSE DATE_TRUNC('day', cr.redeemed_at)::TIMESTAMPTZ
    END as date,
    COUNT(*)::INT as redemptions
  FROM coupon_redemptions cr
  JOIN coupons c ON cr.coupon_id = c.id
  WHERE c.restaurant_id = p_restaurant_id
    AND cr.redeemed_at >= v_start_date
    AND cr.valid = true
  GROUP BY 
    CASE 
      WHEN p_period = 'day' THEN DATE_TRUNC('hour', cr.redeemed_at)
      ELSE DATE_TRUNC('day', cr.redeemed_at)::TIMESTAMPTZ
    END
  ORDER BY date;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get coupon views over time
-- For 'day' period: groups by hour
-- For 'week'/'month' periods: groups by day
CREATE OR REPLACE FUNCTION get_coupon_views_over_time(
  p_restaurant_id UUID,
  p_period TEXT DEFAULT 'month'
)
RETURNS TABLE (
  date TIMESTAMPTZ,
  views INT
) AS $$
DECLARE
  v_start_date TIMESTAMPTZ;
BEGIN
  CASE p_period
    WHEN 'day' THEN v_start_date := NOW() - INTERVAL '1 day';
    WHEN 'week' THEN v_start_date := NOW() - INTERVAL '7 days';
    WHEN 'month' THEN v_start_date := NOW() - INTERVAL '30 days';
    ELSE v_start_date := NOW() - INTERVAL '30 days';
  END CASE;

  RETURN QUERY
  SELECT 
    CASE 
      WHEN p_period = 'day' THEN DATE_TRUNC('hour', cv.viewed_at)
      ELSE DATE_TRUNC('day', cv.viewed_at)::TIMESTAMPTZ
    END as date,
    COUNT(DISTINCT (
      cv.coupon_id || '|' || 
      COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || 
      CASE 
        WHEN p_period = 'day' THEN DATE_TRUNC('hour', cv.viewed_at)::TEXT
        ELSE DATE(cv.viewed_at)::TEXT
      END
    ))::INT as views
  FROM coupon_views cv
  JOIN coupons c ON cv.coupon_id = c.id
  WHERE c.restaurant_id = p_restaurant_id
    AND cv.viewed_at >= v_start_date
  GROUP BY 
    CASE 
      WHEN p_period = 'day' THEN DATE_TRUNC('hour', cv.viewed_at)
      ELSE DATE_TRUNC('day', cv.viewed_at)::TIMESTAMPTZ
    END
  ORDER BY date;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get total views and redemptions summary
CREATE OR REPLACE FUNCTION get_analytics_summary(
  p_restaurant_id UUID,
  p_period TEXT DEFAULT 'month'
)
RETURNS JSON AS $$
DECLARE
  v_start_date TIMESTAMPTZ;
  v_total_views INT;
  v_total_redemptions INT;
BEGIN
  CASE p_period
    WHEN 'day' THEN v_start_date := NOW() - INTERVAL '1 day';
    WHEN 'week' THEN v_start_date := NOW() - INTERVAL '7 days';
    WHEN 'month' THEN v_start_date := NOW() - INTERVAL '30 days';
    ELSE v_start_date := NOW() - INTERVAL '30 days';
  END CASE;

  -- Get total views (count distinct user-coupon pairs per day to avoid duplicates)
  SELECT COUNT(DISTINCT (cv.coupon_id || '|' || COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || DATE(cv.viewed_at)::TEXT)) INTO v_total_views
  FROM coupon_views cv
  JOIN coupons c ON cv.coupon_id = c.id
  WHERE c.restaurant_id = p_restaurant_id
    AND cv.viewed_at >= v_start_date;

  -- Get total redemptions
  SELECT COUNT(*) INTO v_total_redemptions
  FROM coupon_redemptions cr
  JOIN coupons c ON cr.coupon_id = c.id
  WHERE c.restaurant_id = p_restaurant_id
    AND cr.redeemed_at >= v_start_date
    AND cr.valid = true;

  RETURN json_build_object(
    'total_views', v_total_views,
    'total_redemptions', v_total_redemptions,
    'period', p_period,
    'start_date', v_start_date
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get top performing coupons (by redemptions)
CREATE OR REPLACE FUNCTION get_top_performing_coupons(
  p_restaurant_id UUID,
  p_period TEXT DEFAULT 'month',
  p_limit INT DEFAULT 10
)
RETURNS TABLE (
  coupon_id UUID,
  coupon_title TEXT,
  redemptions INT,
  saves INT,
  views INT,
  conversion_rate NUMERIC
) AS $$
DECLARE
  v_start_date TIMESTAMPTZ;
BEGIN
  CASE p_period
    WHEN 'day' THEN v_start_date := NOW() - INTERVAL '1 day';
    WHEN 'week' THEN v_start_date := NOW() - INTERVAL '7 days';
    WHEN 'month' THEN v_start_date := NOW() - INTERVAL '30 days';
    ELSE v_start_date := NOW() - INTERVAL '30 days';
  END CASE;

  RETURN QUERY
  SELECT 
    c.id as coupon_id,
    c.title as coupon_title,
    COUNT(DISTINCT cr.id)::INT as redemptions,
    COUNT(DISTINCT sc.id)::INT as saves,
    COUNT(DISTINCT (cv.coupon_id || '|' || COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || DATE(cv.viewed_at)::TEXT))::INT as views,
    CASE 
      WHEN COUNT(DISTINCT (cv.coupon_id || '|' || COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || DATE(cv.viewed_at)::TEXT)) > 0 
      THEN ROUND((COUNT(DISTINCT cr.id)::NUMERIC / COUNT(DISTINCT (cv.coupon_id || '|' || COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || DATE(cv.viewed_at)::TEXT))::NUMERIC) * 100, 2)
      ELSE 0
    END as conversion_rate
  FROM coupons c
  LEFT JOIN coupon_redemptions cr ON c.id = cr.coupon_id 
    AND cr.redeemed_at >= v_start_date
    AND cr.valid = true
  LEFT JOIN saved_coupons sc ON c.id = sc.coupon_id 
    AND sc.saved_at >= v_start_date
  LEFT JOIN coupon_views cv ON c.id = cv.coupon_id 
    AND cv.viewed_at >= v_start_date
  WHERE c.restaurant_id = p_restaurant_id
  GROUP BY c.id, c.title
  ORDER BY redemptions DESC, saves DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get most saved coupons
CREATE OR REPLACE FUNCTION get_most_saved_coupons(
  p_restaurant_id UUID,
  p_period TEXT DEFAULT 'month',
  p_limit INT DEFAULT 10
)
RETURNS TABLE (
  coupon_id UUID,
  coupon_title TEXT,
  saves INT,
  redemptions INT,
  views INT,
  save_to_redemption_rate NUMERIC
) AS $$
DECLARE
  v_start_date TIMESTAMPTZ;
BEGIN
  CASE p_period
    WHEN 'day' THEN v_start_date := NOW() - INTERVAL '1 day';
    WHEN 'week' THEN v_start_date := NOW() - INTERVAL '7 days';
    WHEN 'month' THEN v_start_date := NOW() - INTERVAL '30 days';
    ELSE v_start_date := NOW() - INTERVAL '30 days';
  END CASE;

  RETURN QUERY
  SELECT 
    c.id as coupon_id,
    c.title as coupon_title,
    COUNT(DISTINCT sc.id)::INT as saves,
    COUNT(DISTINCT cr.id)::INT as redemptions,
    COUNT(DISTINCT (cv.coupon_id || '|' || COALESCE(cv.user_id::TEXT, 'anonymous') || '|' || DATE(cv.viewed_at)::TEXT))::INT as views,
    CASE 
      WHEN COUNT(DISTINCT sc.id) > 0 
      THEN ROUND((COUNT(DISTINCT cr.id)::NUMERIC / COUNT(DISTINCT sc.id)::NUMERIC) * 100, 2)
      ELSE 0
    END as save_to_redemption_rate
  FROM coupons c
  LEFT JOIN saved_coupons sc ON c.id = sc.coupon_id 
    AND sc.saved_at >= v_start_date
  LEFT JOIN coupon_redemptions cr ON c.id = cr.coupon_id 
    AND cr.redeemed_at >= v_start_date
    AND cr.valid = true
  LEFT JOIN coupon_views cv ON c.id = cv.coupon_id 
    AND cv.viewed_at >= v_start_date
  WHERE c.restaurant_id = p_restaurant_id
  GROUP BY c.id, c.title
  HAVING COUNT(DISTINCT sc.id) > 0
  ORDER BY saves DESC, redemptions DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant execute permissions
GRANT EXECUTE ON FUNCTION get_redemptions_over_time(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION get_coupon_views_over_time(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION get_analytics_summary(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION get_top_performing_coupons(UUID, TEXT, INT) TO authenticated;
GRANT EXECUTE ON FUNCTION get_most_saved_coupons(UUID, TEXT, INT) TO authenticated;


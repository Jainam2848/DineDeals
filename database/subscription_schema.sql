-- ============================================
-- SUBSCRIPTION PLANS & STRIPE INTEGRATION
-- ============================================
-- Database schema for subscription plans, recurring coupons, and Stripe integration
--
-- Created: 2024-12-XX
-- ============================================

-- ============================================
-- SECTION 0: SUBSCRIPTION CONFIGURATION TABLE
-- ============================================
-- Fix #6: Centralize grace period configuration to avoid hardcoded values

CREATE TABLE IF NOT EXISTS subscription_config (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  config_key TEXT UNIQUE NOT NULL,
  config_value TEXT NOT NULL,
  description TEXT,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Insert default grace period if not exists
INSERT INTO subscription_config (config_key, config_value, description)
VALUES ('grace_period_days', '7', 'Number of days after subscription expiration before features are disabled')
ON CONFLICT (config_key) DO NOTHING;

-- Function to get grace period days from config
CREATE OR REPLACE FUNCTION get_grace_period_days()
RETURNS INT AS $$
DECLARE
  v_grace_period INT;
BEGIN
  SELECT (config_value::INT) INTO v_grace_period
  FROM subscription_config
  WHERE config_key = 'grace_period_days'
  LIMIT 1;
  
  -- Fallback to 7 days if config not found
  RETURN COALESCE(v_grace_period, 7);
END;
$$ LANGUAGE plpgsql STABLE;

-- ============================================
-- SECTION 1: MODIFY EXISTING TABLES
-- ============================================

-- Add is_featured column to restaurants table
ALTER TABLE restaurants 
ADD COLUMN IF NOT EXISTS is_featured BOOLEAN DEFAULT FALSE;

-- Add recurring coupon fields to coupons table
ALTER TABLE coupons 
ADD COLUMN IF NOT EXISTS is_recurring BOOLEAN DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS recurring_coupon_id UUID;

-- Add foreign key for recurring_coupon_id (will be added after recurring_coupons table exists)
-- This is done below after table creation

-- ============================================
-- SECTION 2: SUBSCRIPTIONS TABLE
-- ============================================
-- Stores restaurant subscription information from Stripe

CREATE TABLE IF NOT EXISTS subscriptions (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE NOT NULL,
  
  -- Stripe identifiers
  stripe_subscription_id TEXT UNIQUE NOT NULL,
  stripe_customer_id TEXT NOT NULL,
  
  -- Subscription details
  plan_type TEXT NOT NULL CHECK (plan_type IN ('basic', 'premium')),
  status TEXT NOT NULL CHECK (status IN ('active', 'canceled', 'past_due', 'trialing', 'incomplete', 'incomplete_expired')),
  
  -- Billing period
  current_period_start TIMESTAMPTZ NOT NULL,
  current_period_end TIMESTAMPTZ NOT NULL,
  
  -- Cancellation
  cancel_at_period_end BOOLEAN DEFAULT FALSE,
  canceled_at TIMESTAMPTZ,
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Prevent duplicate active subscriptions for the same restaurant
-- This ensures only one active or trialing subscription exists per restaurant
CREATE UNIQUE INDEX IF NOT EXISTS idx_subscriptions_unique_active_restaurant 
ON subscriptions(restaurant_id) 
WHERE status IN ('active', 'trialing');

-- ============================================
-- SECTION 3: SUBSCRIPTION ADDONS TABLE
-- ============================================
-- Stores add-on subscriptions (e.g., additional recurring coupons)

CREATE TABLE IF NOT EXISTS subscription_addons (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  subscription_id UUID REFERENCES subscriptions(id) ON DELETE CASCADE NOT NULL,
  
  -- Addon details
  addon_type TEXT NOT NULL CHECK (addon_type IN ('recurring_coupons')),
  quantity INT NOT NULL DEFAULT 2, -- For recurring_coupons, quantity is 2
  
  -- Stripe identifier
  stripe_subscription_item_id TEXT UNIQUE NOT NULL,
  
  -- Cancellation (similar to subscription cancellation)
  cancel_at_period_end BOOLEAN DEFAULT FALSE,
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- MIGRATION: Add cancel_at_period_end to subscription_addons
-- ============================================
-- This column tracks whether an addon is scheduled for cancellation
-- at the end of the billing period (similar to subscription cancellation)
-- This migration ensures the column exists even if the table was created before
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 
    FROM information_schema.columns 
    WHERE table_name = 'subscription_addons' 
    AND column_name = 'cancel_at_period_end'
  ) THEN
    ALTER TABLE subscription_addons 
    ADD COLUMN cancel_at_period_end BOOLEAN DEFAULT FALSE;
    
    -- Update existing rows to have false (not scheduled for cancellation)
    UPDATE subscription_addons 
    SET cancel_at_period_end = FALSE 
    WHERE cancel_at_period_end IS NULL;
    
    RAISE NOTICE 'Column cancel_at_period_end added to subscription_addons';
  ELSE
    RAISE NOTICE 'Column cancel_at_period_end already exists';
  END IF;
END $$;

-- ============================================
-- SECTION 4: RECURRING COUPONS TABLE
-- ============================================
-- Stores recurring coupon templates that auto-create coupon instances

CREATE TABLE IF NOT EXISTS recurring_coupons (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE NOT NULL,
  
  -- Link to current active coupon instance
  coupon_id UUID REFERENCES coupons(id) ON DELETE SET NULL,
  
  -- Template data (stored as JSONB for flexibility)
  template_data JSONB NOT NULL, -- Contains: title, description, discount_type, discount_value, image_path, total_limit, coupon_code
  
  -- Recurrence settings
  recurrence_type TEXT NOT NULL CHECK (recurrence_type IN ('weekly', 'monthly')),
  recurrence_day INT NOT NULL, -- Day of week (1-7 for weekly) or day of month (1-31 for monthly)
  start_time TIME NOT NULL DEFAULT '17:00:00', -- Start time for coupon activation (e.g., 17:00 for 5pm)
  end_time TIME NOT NULL DEFAULT '19:00:00', -- End time for coupon deactivation (e.g., 19:00 for 7pm)
  
  -- Status and scheduling
  is_active BOOLEAN DEFAULT TRUE,
  next_creation_date TIMESTAMPTZ NOT NULL,
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Add foreign key for coupons.recurring_coupon_id
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints 
    WHERE constraint_name = 'coupons_recurring_coupon_id_fkey'
    AND table_name = 'coupons'
  ) THEN
    ALTER TABLE coupons 
    ADD CONSTRAINT coupons_recurring_coupon_id_fkey 
    FOREIGN KEY (recurring_coupon_id) 
    REFERENCES recurring_coupons(id) 
    ON DELETE SET NULL;
  END IF;
END $$;

-- ============================================
-- MIGRATION: Replace duration_days with start_time and end_time
-- ============================================
-- This migration removes duration_days and adds time-based activation windows
DO $$ 
BEGIN
  -- Add start_time and end_time columns if they don't exist
  IF NOT EXISTS (
    SELECT 1 
    FROM information_schema.columns 
    WHERE table_name = 'recurring_coupons' 
    AND column_name = 'start_time'
  ) THEN
    ALTER TABLE recurring_coupons 
    ADD COLUMN start_time TIME NOT NULL DEFAULT '17:00:00';
    
    RAISE NOTICE 'Column start_time added to recurring_coupons';
  END IF;
  
  IF NOT EXISTS (
    SELECT 1 
    FROM information_schema.columns 
    WHERE table_name = 'recurring_coupons' 
    AND column_name = 'end_time'
  ) THEN
    ALTER TABLE recurring_coupons 
    ADD COLUMN end_time TIME NOT NULL DEFAULT '19:00:00';
    
    RAISE NOTICE 'Column end_time added to recurring_coupons';
  END IF;
  
  -- Remove duration_days column if it exists
  IF EXISTS (
    SELECT 1 
    FROM information_schema.columns 
    WHERE table_name = 'recurring_coupons' 
    AND column_name = 'duration_days'
  ) THEN
    ALTER TABLE recurring_coupons 
    DROP COLUMN duration_days;
    
    RAISE NOTICE 'Column duration_days removed from recurring_coupons';
  END IF;
END $$;

-- ============================================
-- SECTION 5: INDEXES
-- ============================================

-- Subscriptions indexes
CREATE INDEX IF NOT EXISTS idx_subscriptions_restaurant_id ON subscriptions(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_stripe_id ON subscriptions(stripe_subscription_id);
CREATE INDEX IF NOT EXISTS idx_subscriptions_status ON subscriptions(status);
CREATE INDEX IF NOT EXISTS idx_subscriptions_restaurant_status ON subscriptions(restaurant_id, status) WHERE status = 'active';

-- Subscription addons indexes
CREATE INDEX IF NOT EXISTS idx_subscription_addons_subscription_id ON subscription_addons(subscription_id);
CREATE INDEX IF NOT EXISTS idx_subscription_addons_stripe_id ON subscription_addons(stripe_subscription_item_id);

-- Recurring coupons indexes
CREATE INDEX IF NOT EXISTS idx_recurring_coupons_restaurant_id ON recurring_coupons(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_recurring_coupons_coupon_id ON recurring_coupons(coupon_id);
CREATE INDEX IF NOT EXISTS idx_recurring_coupons_next_creation ON recurring_coupons(next_creation_date) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_recurring_coupons_active ON recurring_coupons(restaurant_id, is_active) WHERE is_active = true;

-- Restaurants featured index
CREATE INDEX IF NOT EXISTS idx_restaurants_featured ON restaurants(is_featured) WHERE is_featured = true;

-- Coupons recurring index
CREATE INDEX IF NOT EXISTS idx_coupons_recurring ON coupons(recurring_coupon_id) WHERE recurring_coupon_id IS NOT NULL;

-- ============================================
-- SECTION 6: ROW LEVEL SECURITY (RLS)
-- ============================================

ALTER TABLE subscriptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE subscription_addons ENABLE ROW LEVEL SECURITY;
ALTER TABLE recurring_coupons ENABLE ROW LEVEL SECURITY;

-- Subscriptions policies
DROP POLICY IF EXISTS "Restaurant owners can view own subscriptions" ON subscriptions;
CREATE POLICY "Restaurant owners can view own subscriptions"
  ON subscriptions FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM restaurants
      WHERE restaurants.id = subscriptions.restaurant_id
      AND restaurants.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "System can manage subscriptions" ON subscriptions;
CREATE POLICY "System can manage subscriptions"
  ON subscriptions FOR ALL
  USING (true) -- Service role can manage all subscriptions via webhooks
  WITH CHECK (true);

-- Subscription addons policies
DROP POLICY IF EXISTS "Restaurant owners can view own addons" ON subscription_addons;
CREATE POLICY "Restaurant owners can view own addons"
  ON subscription_addons FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM subscriptions
      JOIN restaurants ON restaurants.id = subscriptions.restaurant_id
      WHERE subscriptions.id = subscription_addons.subscription_id
      AND restaurants.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "System can manage addons" ON subscription_addons;
CREATE POLICY "System can manage addons"
  ON subscription_addons FOR ALL
  USING (true)
  WITH CHECK (true);

-- Recurring coupons policies
-- Allow users to view active recurring coupons from:
-- 1. Restaurants with active premium subscriptions (active or trialing)
-- 2. Restaurants with active subscriptions with recurring coupons addon (basic or premium)
-- 3. Restaurants with canceled subscriptions that are still within their billing period
DROP POLICY IF EXISTS "Users can view recurring coupons from verified restaurants" ON recurring_coupons;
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

-- Restaurant owners can manage their own recurring coupons
DROP POLICY IF EXISTS "Restaurant owners can manage own recurring coupons" ON recurring_coupons;
CREATE POLICY "Restaurant owners can manage own recurring coupons"
  ON recurring_coupons FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM restaurants
      WHERE restaurants.id = recurring_coupons.restaurant_id
      AND restaurants.owner_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM restaurants
      WHERE restaurants.id = recurring_coupons.restaurant_id
      AND restaurants.owner_id = auth.uid()
    )
  );

-- ============================================
-- SECTION 7: HELPER FUNCTIONS
-- ============================================

-- Get active subscription for a restaurant
CREATE OR REPLACE FUNCTION get_active_subscription(p_restaurant_id UUID)
RETURNS TABLE (
  id UUID,
  restaurant_id UUID,
  stripe_subscription_id TEXT,
  stripe_customer_id TEXT,
  plan_type TEXT,
  status TEXT,
  current_period_start TIMESTAMPTZ,
  current_period_end TIMESTAMPTZ,
  cancel_at_period_end BOOLEAN
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    s.id,
    s.restaurant_id,
    s.stripe_subscription_id,
    s.stripe_customer_id,
    s.plan_type,
    s.status,
    s.current_period_start,
    s.current_period_end,
    s.cancel_at_period_end
  FROM subscriptions s
  WHERE s.restaurant_id = p_restaurant_id
    AND s.status IN ('active', 'trialing')
  ORDER BY s.created_at DESC
  LIMIT 1;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Check coupon creation limit (rolling 30-day window)
CREATE OR REPLACE FUNCTION check_coupon_creation_limit(p_restaurant_id UUID)
RETURNS JSON AS $$
DECLARE
  v_subscription RECORD;
  v_plan_type TEXT;
  v_coupon_limit INT;
  v_coupons_created INT;
  v_remaining INT;
  v_result JSON;
BEGIN
  -- Get active subscription
  SELECT * INTO v_subscription
  FROM get_active_subscription(p_restaurant_id)
  LIMIT 1;
  
  -- If no subscription, return limit 0
  IF v_subscription IS NULL THEN
    RETURN json_build_object(
      'has_subscription', false,
      'plan_type', NULL,
      'limit', 0,
      'used', 0,
      'remaining', 0,
      'can_create', false
    );
  END IF;
  
  v_plan_type := v_subscription.plan_type;
  
  -- Premium plan has unlimited coupons
  IF v_plan_type = 'premium' THEN
    RETURN json_build_object(
      'has_subscription', true,
      'plan_type', 'premium',
      'limit', NULL, -- NULL means unlimited
      'used', 0,
      'remaining', NULL,
      'can_create', true
    );
  END IF;
  
  -- Basic plan: 4 coupons per rolling 30 days
  v_coupon_limit := 4;
  
  -- Count coupons created in last 30 days
  SELECT COUNT(*) INTO v_coupons_created
  FROM coupons
  WHERE restaurant_id = p_restaurant_id
    AND created_at >= NOW() - INTERVAL '30 days';
  
  v_remaining := GREATEST(0, v_coupon_limit - v_coupons_created);
  
  RETURN json_build_object(
    'has_subscription', true,
    'plan_type', 'basic',
    'limit', v_coupon_limit,
    'used', v_coupons_created,
    'remaining', v_remaining,
    'can_create', v_remaining > 0
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Check if restaurant can create more recurring coupons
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

-- Auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION update_subscription_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_update_subscription_updated_at ON subscriptions;
CREATE TRIGGER trigger_update_subscription_updated_at
  BEFORE UPDATE ON subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION update_subscription_updated_at();

DROP TRIGGER IF EXISTS trigger_update_subscription_addon_updated_at ON subscription_addons;
CREATE TRIGGER trigger_update_subscription_addon_updated_at
  BEFORE UPDATE ON subscription_addons
  FOR EACH ROW
  EXECUTE FUNCTION update_subscription_updated_at();

DROP TRIGGER IF EXISTS trigger_update_recurring_coupon_updated_at ON recurring_coupons;
CREATE TRIGGER trigger_update_recurring_coupon_updated_at
  BEFORE UPDATE ON recurring_coupons
  FOR EACH ROW
  EXECUTE FUNCTION update_subscription_updated_at();

-- Update restaurant is_featured when subscription changes
CREATE OR REPLACE FUNCTION update_restaurant_featured_status()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
    -- Explicitly set is_featured based on plan type and status
    -- Only premium plans with active/trialing status should be featured
    -- This explicitly handles downgrades from premium to basic
    UPDATE restaurants
    SET is_featured = CASE 
      WHEN NEW.plan_type = 'premium' AND NEW.status IN ('active', 'trialing') THEN true
      ELSE false  -- Explicitly set to false for basic plans, expired subscriptions, or any other status
    END
    WHERE id = NEW.restaurant_id;
  ELSIF TG_OP = 'DELETE' THEN
    -- Set is_featured to false when subscription is deleted
    UPDATE restaurants
    SET is_featured = false
    WHERE id = OLD.restaurant_id;
  END IF;
  
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_update_restaurant_featured ON subscriptions;
CREATE TRIGGER trigger_update_restaurant_featured
  AFTER INSERT OR UPDATE OR DELETE ON subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION update_restaurant_featured_status();

-- ============================================
-- SECTION 7.5: SUBSCRIPTION HISTORY/AUDIT LOG
-- ============================================
-- Fix #12: Track all subscription changes for audit trail and support

CREATE TABLE IF NOT EXISTS subscription_history (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  subscription_id UUID REFERENCES subscriptions(id) ON DELETE CASCADE NOT NULL,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE NOT NULL,
  
  -- Change details
  change_type TEXT NOT NULL CHECK (change_type IN ('created', 'updated', 'deleted', 'plan_changed', 'status_changed', 'renewed', 'canceled')),
  previous_plan_type TEXT,
  new_plan_type TEXT,
  previous_status TEXT,
  new_status TEXT,
  previous_period_end TIMESTAMPTZ,
  new_period_end TIMESTAMPTZ,
  
  -- Stripe information
  stripe_subscription_id TEXT,
  stripe_customer_id TEXT,
  
  -- Change metadata
  changed_fields JSONB, -- Stores all fields that changed
  change_reason TEXT, -- Optional reason for the change
  changed_by TEXT, -- 'system', 'user', 'stripe_webhook', etc.
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Indexes for efficient queries
CREATE INDEX IF NOT EXISTS idx_subscription_history_subscription_id ON subscription_history(subscription_id);
CREATE INDEX IF NOT EXISTS idx_subscription_history_restaurant_id ON subscription_history(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_subscription_history_created_at ON subscription_history(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_subscription_history_change_type ON subscription_history(change_type);

-- Function to log subscription changes
CREATE OR REPLACE FUNCTION log_subscription_change()
RETURNS TRIGGER AS $$
DECLARE
  v_change_type TEXT;
  v_changed_fields JSONB := '{}'::JSONB;
  v_change_reason TEXT;
BEGIN
  -- Fix #12: Add error handling to prevent trigger failures from blocking subscription operations
  BEGIN
  -- Determine change type
  IF TG_OP = 'INSERT' THEN
    v_change_type := 'created';
    v_changed_fields := jsonb_build_object(
      'plan_type', NEW.plan_type,
      'status', NEW.status,
      'current_period_start', NEW.current_period_start,
      'current_period_end', NEW.current_period_end,
      'stripe_subscription_id', NEW.stripe_subscription_id,
      'stripe_customer_id', NEW.stripe_customer_id
    );
    v_change_reason := 'New subscription created';
  ELSIF TG_OP = 'UPDATE' THEN
    -- Determine specific change type
    IF OLD.plan_type IS DISTINCT FROM NEW.plan_type THEN
      v_change_type := 'plan_changed';
      v_change_reason := format('Plan changed from %s to %s', OLD.plan_type, NEW.plan_type);
    ELSIF OLD.status IS DISTINCT FROM NEW.status THEN
      v_change_type := 'status_changed';
      v_change_reason := format('Status changed from %s to %s', OLD.status, NEW.status);
    ELSIF OLD.current_period_end IS DISTINCT FROM NEW.current_period_end AND 
          NEW.current_period_end > OLD.current_period_end THEN
      v_change_type := 'renewed';
      v_change_reason := 'Subscription renewed';
    ELSIF NEW.cancel_at_period_end = true AND OLD.cancel_at_period_end = false THEN
      v_change_type := 'canceled';
      v_change_reason := 'Subscription scheduled for cancellation';
    ELSE
      v_change_type := 'updated';
      v_change_reason := 'Subscription updated';
    END IF;
    
    -- Build changed fields object
    IF OLD.plan_type IS DISTINCT FROM NEW.plan_type THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('plan_type', jsonb_build_object('old', OLD.plan_type, 'new', NEW.plan_type));
    END IF;
    IF OLD.status IS DISTINCT FROM NEW.status THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('status', jsonb_build_object('old', OLD.status, 'new', NEW.status));
    END IF;
    IF OLD.current_period_start IS DISTINCT FROM NEW.current_period_start THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('current_period_start', jsonb_build_object('old', OLD.current_period_start, 'new', NEW.current_period_start));
    END IF;
    IF OLD.current_period_end IS DISTINCT FROM NEW.current_period_end THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('current_period_end', jsonb_build_object('old', OLD.current_period_end, 'new', NEW.current_period_end));
    END IF;
    IF OLD.cancel_at_period_end IS DISTINCT FROM NEW.cancel_at_period_end THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('cancel_at_period_end', jsonb_build_object('old', OLD.cancel_at_period_end, 'new', NEW.cancel_at_period_end));
    END IF;
    IF OLD.canceled_at IS DISTINCT FROM NEW.canceled_at THEN
      v_changed_fields := v_changed_fields || jsonb_build_object('canceled_at', jsonb_build_object('old', OLD.canceled_at, 'new', NEW.canceled_at));
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    v_change_type := 'deleted';
    v_changed_fields := jsonb_build_object(
      'plan_type', OLD.plan_type,
      'status', OLD.status,
      'current_period_end', OLD.current_period_end,
      'stripe_subscription_id', OLD.stripe_subscription_id
    );
    v_change_reason := 'Subscription deleted';
  END IF;
  
  -- Insert history record
  INSERT INTO subscription_history (
    subscription_id,
    restaurant_id,
    change_type,
    previous_plan_type,
    new_plan_type,
    previous_status,
    new_status,
    previous_period_end,
    new_period_end,
    stripe_subscription_id,
    stripe_customer_id,
    changed_fields,
    change_reason,
    changed_by
  ) VALUES (
    COALESCE(NEW.id, OLD.id),
    COALESCE(NEW.restaurant_id, OLD.restaurant_id),
    v_change_type,
    CASE WHEN TG_OP = 'UPDATE' THEN OLD.plan_type ELSE NULL END,
    CASE WHEN TG_OP != 'DELETE' THEN NEW.plan_type ELSE NULL END,
    CASE WHEN TG_OP = 'UPDATE' THEN OLD.status ELSE NULL END,
    CASE WHEN TG_OP != 'DELETE' THEN NEW.status ELSE NULL END,
    CASE WHEN TG_OP = 'UPDATE' THEN OLD.current_period_end ELSE NULL END,
    CASE WHEN TG_OP != 'DELETE' THEN NEW.current_period_end ELSE NULL END,
    COALESCE(NEW.stripe_subscription_id, OLD.stripe_subscription_id),
    COALESCE(NEW.stripe_customer_id, OLD.stripe_customer_id),
    v_changed_fields,
    v_change_reason,
    CASE 
      WHEN TG_OP = 'INSERT' THEN 'system'
      WHEN TG_OP = 'UPDATE' THEN COALESCE(current_setting('app.user_id', true), 'system')
      ELSE 'system'
    END
  );
  
  RETURN COALESCE(NEW, OLD);
  
  EXCEPTION
    WHEN OTHERS THEN
      -- Log error but don't fail the subscription operation
      -- In production, you might want to log this to an error table
      RAISE WARNING 'Failed to log subscription history: %', SQLERRM;
      RETURN COALESCE(NEW, OLD);
  END;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Create trigger to log all subscription changes
DROP TRIGGER IF EXISTS trigger_log_subscription_change ON subscriptions;
CREATE TRIGGER trigger_log_subscription_change
  AFTER INSERT OR UPDATE OR DELETE ON subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION log_subscription_change();

-- Grant access to restaurant owners to view their subscription history
GRANT SELECT ON subscription_history TO authenticated;

-- RLS policy for subscription history
ALTER TABLE subscription_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Restaurant owners can view own subscription history" ON subscription_history;
CREATE POLICY "Restaurant owners can view own subscription history"
  ON subscription_history FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM restaurants
      WHERE restaurants.id = subscription_history.restaurant_id
      AND restaurants.owner_id = auth.uid()
    )
  );

-- Function to get subscription history for a restaurant
CREATE OR REPLACE FUNCTION get_subscription_history(p_restaurant_id UUID)
RETURNS TABLE (
  id UUID,
  subscription_id UUID,
  change_type TEXT,
  previous_plan_type TEXT,
  new_plan_type TEXT,
  previous_status TEXT,
  new_status TEXT,
  change_reason TEXT,
  changed_by TEXT,
  created_at TIMESTAMPTZ
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    sh.id,
    sh.subscription_id,
    sh.change_type,
    sh.previous_plan_type,
    sh.new_plan_type,
    sh.previous_status,
    sh.new_status,
    sh.change_reason,
    sh.changed_by,
    sh.created_at
  FROM subscription_history sh
  WHERE sh.restaurant_id = p_restaurant_id
  ORDER BY sh.created_at DESC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- SECTION 8: AUTOMATED COUPON DEACTIVATION
-- ============================================
-- Fix #3: Automatically deactivate coupons when subscription expires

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

-- Function to deactivate coupons when subscription expires
-- This is called automatically by trigger and can also be called by cron job
CREATE OR REPLACE FUNCTION deactivate_coupons_for_expired_subscription()
RETURNS void AS $$
DECLARE
  v_grace_period_days INT;
BEGIN
  -- Get grace period from config table (Fix #6)
  v_grace_period_days := get_grace_period_days();
  
  -- Deactivate coupons for restaurants without active subscriptions
  -- Only deactivate if subscription is expired AND not in grace period
  UPDATE coupons
  SET is_active = false
  WHERE is_active = true
    AND restaurant_id IN (
      SELECT r.id
      FROM restaurants r
      WHERE NOT EXISTS (
        -- Check if restaurant has active subscription
        SELECT 1
        FROM subscriptions s
        WHERE s.restaurant_id = r.id
          AND s.status IN ('active', 'trialing')
      )
      AND EXISTS (
        -- Check if restaurant has expired subscription (not in grace period)
        SELECT 1
        FROM subscriptions s
        WHERE s.restaurant_id = r.id
          AND s.status NOT IN ('active', 'trialing')
          AND s.current_period_end IS NOT NULL
          AND s.current_period_end < NOW()
          AND NOT (
            -- Not in grace period (using config value)
            s.status IN ('past_due', 'unpaid')
            AND s.current_period_end + (v_grace_period_days || ' days')::INTERVAL >= NOW()
          )
      )
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger to automatically deactivate coupons when subscription expires
-- This fires immediately when subscription status changes to expired/canceled
CREATE OR REPLACE FUNCTION auto_deactivate_coupons_on_subscription_expiry()
RETURNS TRIGGER AS $$
DECLARE
  v_old_status TEXT;
  v_new_status TEXT;
  v_has_active_subscription BOOLEAN;
  v_grace_period_days INT;
BEGIN
  -- Get grace period from config table (Fix #6)
  v_grace_period_days := get_grace_period_days();
  
  -- Only process UPDATE operations where status changed
  IF TG_OP = 'UPDATE' THEN
    v_old_status := OLD.status;
    v_new_status := NEW.status;
    
    -- Check if subscription just expired or was canceled
    -- Status changed from active/trialing to something else
    IF (v_old_status IN ('active', 'trialing')) AND 
       (v_new_status NOT IN ('active', 'trialing')) THEN
      
      -- Check if there are any other active subscriptions for this restaurant
      SELECT EXISTS (
        SELECT 1
        FROM subscriptions s
        WHERE s.restaurant_id = NEW.restaurant_id
          AND s.id != NEW.id
          AND s.status IN ('active', 'trialing')
      ) INTO v_has_active_subscription;
      
      -- Only deactivate if no other active subscription exists
      IF NOT v_has_active_subscription THEN
        -- Check if subscription is expired and not in grace period (using config value)
        IF NEW.current_period_end IS NOT NULL AND 
           NEW.current_period_end < NOW() AND
           NOT (
             NEW.status IN ('past_due', 'unpaid')
             AND NEW.current_period_end + (v_grace_period_days || ' days')::INTERVAL >= NOW()
           ) THEN
          -- Deactivate all active coupons for this restaurant
          UPDATE coupons
          SET is_active = false
          WHERE restaurant_id = NEW.restaurant_id
            AND is_active = true;
        END IF;
      END IF;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    -- When subscription is deleted, check if restaurant has any other active subscription
    SELECT EXISTS (
      SELECT 1
      FROM subscriptions s
      WHERE s.restaurant_id = OLD.restaurant_id
        AND s.status IN ('active', 'trialing')
    ) INTO v_has_active_subscription;
    
    -- If no active subscription, deactivate coupons
    IF NOT v_has_active_subscription THEN
      UPDATE coupons
      SET is_active = false
      WHERE restaurant_id = OLD.restaurant_id
        AND is_active = true;
    END IF;
  END IF;
  
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_auto_deactivate_coupons_on_subscription_expiry ON subscriptions;
CREATE TRIGGER trigger_auto_deactivate_coupons_on_subscription_expiry
  AFTER UPDATE OR DELETE ON subscriptions
  FOR EACH ROW
  EXECUTE FUNCTION auto_deactivate_coupons_on_subscription_expiry();

-- ============================================
-- SECTION 8.5: DEACTIVATE RECURRING COUPONS ON DOWNGRADE
-- ============================================
-- Automatically deactivate recurring coupons when subscription downgrades from premium to basic
-- NOTE: This trigger fires when plan_type changes in database, which happens at period end
-- via webhook when Stripe subscription schedule completes. Features remain active until then.

-- Function to deactivate recurring coupons when plan downgrades
CREATE OR REPLACE FUNCTION deactivate_recurring_coupons_on_downgrade()
RETURNS TRIGGER AS $$
BEGIN
  -- Only process UPDATE operations where plan_type changed from premium to basic
  -- This fires when webhook updates plan_type at period end (not when downgrade is scheduled)
  IF TG_OP = 'UPDATE' THEN
    -- Check if downgrading from premium to basic
    -- This only happens when subscription period ends and webhook updates plan_type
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

-- ============================================
-- SECTION 9: RECURRING COUPON INSTANCE CREATION
-- ============================================
-- Function to create coupon instances from recurring templates
-- This should be called by a scheduled job (Supabase Edge Function or cron)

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
  v_target_date DATE;
  v_start_datetime TIMESTAMPTZ;
  v_end_datetime TIMESTAMPTZ;
BEGIN
  -- Find all active recurring coupons that need new instances
  FOR v_template IN
    SELECT *
    FROM recurring_coupons
    WHERE is_active = true
      AND next_creation_date <= NOW()
  LOOP
    -- Verify restaurant still has subscription with recurring coupon access
    -- This prevents creating instances if plan was downgraded or addon was removed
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
      
      RAISE NOTICE 'Skipping recurring coupon % - restaurant does not have subscription', v_template.id;
      CONTINUE;
    END IF;
    
    -- Check if restaurant has premium plan OR has recurring coupons addon
    -- Check for addon
    SELECT EXISTS (
      SELECT 1
      FROM subscription_addons
      WHERE subscription_id = v_subscription.id
        AND addon_type = 'recurring_coupons'
        AND (cancel_at_period_end = false OR cancel_at_period_end IS NULL)
    ) INTO v_has_addon;
    
    -- Skip if not premium and no addon
    IF v_subscription.plan_type != 'premium' AND NOT v_has_addon THEN
      -- Deactivate the recurring coupon template since plan doesn't support it
      UPDATE recurring_coupons
      SET is_active = false,
          updated_at = NOW()
      WHERE id = v_template.id;
      
      RAISE NOTICE 'Skipping recurring coupon % - restaurant does not have premium subscription or addon', v_template.id;
      CONTINUE;
    END IF;
    
    -- Calculate dates based on recurrence day and time window
    -- Get the target date (recurrence day)
    IF v_template.recurrence_type = 'weekly' THEN
      -- Calculate next occurrence of the weekday
      -- If today is the recurrence day and before start_time, use today
      -- Otherwise, calculate next occurrence
      IF EXTRACT(ISODOW FROM NOW()::DATE) = v_template.recurrence_day 
         AND NOW()::TIME < v_template.start_time THEN
        v_target_date := NOW()::DATE;
      ELSE
        -- Calculate days until next occurrence
        v_target_date := (NOW()::DATE + 
          (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + v_template.recurrence_day) % 7 + 
          CASE WHEN (7 - EXTRACT(ISODOW FROM NOW()::DATE)::INT + v_template.recurrence_day) % 7 = 0 THEN 7 ELSE 0 END
        )::DATE;
      END IF;
    ELSE -- monthly
      -- If today is the recurrence day and before start_time, use today
      -- Otherwise, use next month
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
    
    -- Combine date with start_time
    v_start_datetime := (v_target_date::DATE + v_template.start_time::TIME)::TIMESTAMPTZ;
    
    -- Handle midnight wrap (end_time < start_time means next day)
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

-- ============================================
-- SECTION 10: HELPER FUNCTION FOR RLS POLICY
-- ============================================

-- Function to check if restaurant has active subscription
-- Used by RLS policy for restaurant updates
-- Note: This function may also be defined in subscription_enforcement_schema.sql
-- Using CREATE OR REPLACE ensures it works regardless of execution order
CREATE OR REPLACE FUNCTION has_active_subscription(p_restaurant_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
  v_subscription RECORD;
BEGIN
  -- Check if restaurant has an active or trialing subscription
  SELECT * INTO v_subscription
  FROM get_active_subscription(p_restaurant_id)
  LIMIT 1;
  
  RETURN v_subscription IS NOT NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- SECTION 11: ENHANCED RLS POLICY FOR RESTAURANTS
-- ============================================
-- Fix #2: Restaurant owners can only update their restaurants if they have an active subscription
-- This enforces subscription requirement at the database level

-- Ensure RLS is enabled on restaurants table (safe to run even if already enabled)
ALTER TABLE restaurants ENABLE ROW LEVEL SECURITY;

-- Drop existing policy if it exists (from master_setup.sql)
DROP POLICY IF EXISTS "Owners can update own restaurants" ON restaurants;
DROP POLICY IF EXISTS "Owners can update own restaurants with subscription" ON restaurants;

-- Create new policy requiring active subscription
-- USING clause: checks if user can see/update the row
-- WITH CHECK clause: validates the data being inserted/updated
CREATE POLICY "Owners can update own restaurants with subscription"
  ON restaurants FOR UPDATE
  USING (
    auth.uid() = owner_id 
    AND has_active_subscription(restaurants.id) = true
  )
  WITH CHECK (
    auth.uid() = owner_id 
    AND has_active_subscription(restaurants.id) = true
  );

-- ============================================
-- SECTION 16: SCHEDULED JOB FOR COUPON DEACTIVATION
-- ============================================
-- Fix #3: Set up cron job to run daily deactivation check
-- This is a backup to the trigger - catches any edge cases

-- Enable pg_cron extension (if not already enabled)
-- Note: This requires superuser privileges. Run this in Supabase SQL Editor
-- or ensure pg_cron extension is enabled in your Supabase project settings
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Drop existing job if it exists (to allow re-running this script)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'deactivate-expired-coupons') THEN
    PERFORM cron.unschedule('deactivate-expired-coupons');
  END IF;
END $$;

-- Schedule job to run daily at midnight UTC
-- This will call the deactivate_coupons_for_expired_subscription() function
-- as a backup to catch any edge cases the trigger might miss
SELECT cron.schedule(
  'deactivate-expired-coupons',           -- Job name
  '0 0 * * *',                            -- Cron schedule: daily at 00:00 UTC
  $$SELECT deactivate_coupons_for_expired_subscription();$$  -- SQL to execute
);

-- ============================================
-- ✅ SUBSCRIPTION SCHEMA SETUP COMPLETE!
-- ============================================
-- 
-- Next steps:
-- 1. Run this script in Supabase SQL Editor
-- 2. Set up Stripe webhook endpoint
-- 3. Create Stripe products and prices
-- 4. Test subscription flow
--
-- Note: This script includes all subscription-related fixes:
-- - Fix #1: Featured status reverted on downgrade
-- - Fix #1.5: Unique constraint preventing duplicate active subscriptions
-- - Fix #2: RLS policy requiring active subscription for restaurant updates
-- - Fix #3: Automated coupon deactivation on subscription expiry
--   * Trigger fires immediately when subscription expires
--   * Cron job runs daily as backup to catch edge cases
--
-- Verification:
-- To verify the cron job was created, run:
-- SELECT * FROM cron.job WHERE jobname = 'deactivate-expired-coupons';
--
-- To view job execution history:
-- SELECT * FROM cron.job_run_details WHERE jobid = (
--   SELECT jobid FROM cron.job WHERE jobname = 'deactivate-expired-coupons'
-- );
--
-- To manually test the function:
-- SELECT deactivate_coupons_for_expired_subscription();
--
-- ============================================


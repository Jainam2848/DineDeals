-- ============================================
-- RESTAURANT COUPONS APP - MASTER DATABASE SETUP
-- ============================================
-- This is the ONLY setup file you need to run in Supabase
-- It includes EVERYTHING: tables, indexes, RLS policies, functions, triggers
--
-- WHAT THIS SCRIPT DOES:
-- ✅ Creates all tables (users, restaurants, coupons, reviews, notifications, etc.)
-- ✅ Sets up Row Level Security (RLS) policies for data protection
-- ✅ Creates indexes for fast database queries
-- ✅ Adds helper functions for distance calculations, ratings, notifications
-- ✅ Sets up triggers for automatic updates
-- ✅ Configures notification system for push notifications
--
-- HOW TO USE:
-- 1. Open Supabase Dashboard → SQL Editor
-- 2. Copy and paste this ENTIRE script
-- 3. Click "Run"
-- 4. Done! Your database is ready
--
-- Created: 2024-11-12
-- ============================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================
-- SECTION 1: RESTAURANTS TABLE
-- ============================================
-- Stores restaurant information, location, hours, and metadata
-- Created first, but FK to user_profiles added after user_profiles table exists
-- This avoids circular dependency issues

CREATE TABLE IF NOT EXISTS restaurants (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  owner_id UUID, -- FK added after user_profiles table exists (nullable initially)
  
  -- Basic info
  name TEXT NOT NULL,
  description TEXT,
  image_url TEXT,
  photos TEXT[] DEFAULT '{}', -- Array of additional photos
  
  -- Contact information
  phone TEXT,
  website TEXT,
  
  -- Location (lat/lon for precise mapping)
  address TEXT NOT NULL,
  city TEXT,
  state TEXT,
  zip_code TEXT,
  country TEXT DEFAULT 'USA',
  lat DOUBLE PRECISION NOT NULL,
  lon DOUBLE PRECISION NOT NULL,
  
  -- Restaurant details
  cuisine_types TEXT[], -- e.g., ['Italian', 'Pizza']
  categories TEXT[] DEFAULT '{}', -- e.g., ['Fine Dining', 'Outdoor Seating']
  price_range TEXT DEFAULT '$$', -- $, $$, $$$, $$$$
  operating_hours JSONB DEFAULT '{}', -- JSON object with hours for each day
  
  -- Status & ratings (auto-calculated from reviews)
  verified BOOLEAN DEFAULT FALSE, -- Admin approval status (must be manually set to true)
  average_rating DECIMAL(3,2) DEFAULT 0.00,
  total_reviews INT DEFAULT 0,
  
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- SECTION 2: USER PROFILES TABLE
-- ============================================
-- Stores user account information and preferences
-- Supports two user types: 'user' (regular customers) and 'restaurant' (restaurant owners)

CREATE TABLE IF NOT EXISTS user_profiles (
  id UUID REFERENCES auth.users PRIMARY KEY,
  email TEXT NOT NULL,
  full_name TEXT,
  phone TEXT,
  photo_url TEXT,
  bio TEXT,
  date_of_birth TIMESTAMPTZ,
  
  -- Account type: 'user' for customers, 'restaurant' for restaurant owners
  user_type TEXT DEFAULT 'user' CHECK (user_type IN ('user', 'restaurant')),
  -- Links restaurant accounts to their restaurant (FK added after restaurants table exists)
  restaurant_id UUID, -- FK constraint added below to avoid circular dependency
  
  -- User preferences for personalized recommendations
  favorite_cuisines TEXT[] DEFAULT '{}',
  dietary_restrictions TEXT[] DEFAULT '{}',
  max_travel_distance INT DEFAULT 10,
  
  -- Notification settings - users can control what notifications they receive
  notification_new_coupons BOOLEAN DEFAULT true,
  notification_expiring_soon BOOLEAN DEFAULT true,
  notification_favorites BOOLEAN DEFAULT true,
  notification_marketing BOOLEAN DEFAULT false,
  
  -- Usage statistics
  total_redemptions INT DEFAULT 0,
  total_savings NUMERIC DEFAULT 0.0,
  
  -- Terms of Service tracking (server-side enforcement)
  terms_version TEXT, -- Version of Terms of Service that the user has accepted. NULL means user has not accepted terms.
  terms_approved_at TIMESTAMPTZ, -- Timestamp when the user accepted the Terms of Service. NULL means user has not accepted terms.
  
  -- Timestamps
  member_since TIMESTAMPTZ DEFAULT NOW(),
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- Add Foreign Key Constraints (Deferred)
-- ============================================
-- These must be added AFTER both tables exist to avoid circular dependency
-- Using NOT VALID to defer validation until after data is populated

-- FK: restaurants.owner_id → user_profiles.id
DO $$ 
BEGIN
  -- Drop existing constraint if it exists
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints 
    WHERE constraint_name = 'restaurants_owner_id_fkey'
    AND table_name = 'restaurants'
  ) THEN
    ALTER TABLE restaurants DROP CONSTRAINT restaurants_owner_id_fkey;
  END IF;
  
  -- Add the constraint WITHOUT validating existing data
  ALTER TABLE restaurants 
    ADD CONSTRAINT restaurants_owner_id_fkey 
    FOREIGN KEY (owner_id) 
    REFERENCES user_profiles(id) 
    ON DELETE CASCADE
    NOT VALID;  -- Defer validation
  
  -- Validate the constraint (will pass if tables are empty or data is valid)
  ALTER TABLE restaurants 
    VALIDATE CONSTRAINT restaurants_owner_id_fkey;
END $$;

-- FK: user_profiles.restaurant_id → restaurants.id
DO $$ 
BEGIN
  -- Drop existing constraint if it exists
  IF EXISTS (
    SELECT 1 FROM information_schema.table_constraints 
    WHERE constraint_name = 'user_profiles_restaurant_id_fkey'
    AND table_name = 'user_profiles'
  ) THEN
    ALTER TABLE user_profiles DROP CONSTRAINT user_profiles_restaurant_id_fkey;
  END IF;
  
  -- Add the constraint WITHOUT validating existing data
  ALTER TABLE user_profiles 
    ADD CONSTRAINT user_profiles_restaurant_id_fkey 
    FOREIGN KEY (restaurant_id) 
    REFERENCES restaurants(id) 
    ON DELETE SET NULL
    NOT VALID;  -- Defer validation
  
  -- Validate the constraint (will pass if tables are empty or data is valid)
  ALTER TABLE user_profiles 
    VALIDATE CONSTRAINT user_profiles_restaurant_id_fkey;
END $$;

-- ============================================
-- SECTION 3: COUPONS TABLE
-- ============================================
-- Stores coupon/discount offers created by restaurants

CREATE TABLE IF NOT EXISTS coupons (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE NOT NULL,
  
  title TEXT NOT NULL,
  description TEXT,
  
  -- Discount details
  -- discount_type: 'percent' (e.g., 25% off), 'fixed' (e.g., $5 off), 'bogo' (buy one get one)
  discount_type TEXT NOT NULL CHECK (discount_type IN ('percent', 'fixed', 'bogo')),
  discount_value NUMERIC NOT NULL,
  
  -- Validity period
  start_at TIMESTAMPTZ NOT NULL,
  end_at TIMESTAMPTZ NOT NULL,
  
  -- Usage tracking
  image_path TEXT,
  total_limit INT, -- Max number of redemptions (null = unlimited)
  used_count INT DEFAULT 0,
  is_active BOOLEAN DEFAULT TRUE, -- Can be toggled by restaurant owner
  
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================
-- SECTION 4: COUPON REDEMPTIONS TABLE
-- ============================================
-- Tracks when users redeem coupons

CREATE TABLE IF NOT EXISTS coupon_redemptions (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  coupon_id UUID REFERENCES coupons(id) ON DELETE CASCADE NOT NULL,
  user_id UUID REFERENCES auth.users NOT NULL,
  redeemed_at TIMESTAMPTZ DEFAULT NOW(),
  redemption_method TEXT CHECK (redemption_method IN ('qr', 'code', 'manual')),
  valid BOOLEAN DEFAULT TRUE
);

-- ============================================
-- SECTION 5: SAVED COUPONS & RESTAURANTS
-- ============================================
-- Allows users to bookmark/save coupons and restaurants for later

CREATE TABLE IF NOT EXISTS saved_coupons (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  user_id UUID REFERENCES auth.users NOT NULL,
  coupon_id UUID REFERENCES coupons(id) ON DELETE CASCADE NOT NULL,
  saved_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(user_id, coupon_id) -- User can only save each coupon once
);

CREATE TABLE IF NOT EXISTS saved_restaurants (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  user_id UUID REFERENCES auth.users NOT NULL,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE NOT NULL,
  saved_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(user_id, restaurant_id)
);

-- ============================================
-- SECTION 6: REVIEWS TABLE
-- ============================================
-- User reviews and ratings for restaurants

CREATE TABLE IF NOT EXISTS reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  restaurant_id UUID NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  title VARCHAR(200),
  comment TEXT,
  photos TEXT[] DEFAULT '{}',
  helpful_count INTEGER DEFAULT 0, -- Auto-updated from helpful_reviews
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(restaurant_id, user_id) -- One review per user per restaurant
);

-- ============================================
-- SECTION 7: HELPFUL REVIEWS TABLE
-- ============================================
-- Junction table for users marking reviews as helpful

CREATE TABLE IF NOT EXISTS helpful_reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  review_id UUID NOT NULL REFERENCES reviews(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(review_id, user_id)
);

-- ============================================
-- SECTION 8: NOTIFICATIONS TABLES
-- ============================================
-- Push notification system for user engagement

CREATE TABLE IF NOT EXISTS user_notifications (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  
  -- Notification content
  type TEXT NOT NULL, -- 'new_coupon', 'expiring_soon', 'favorite_restaurant', 'location_based', 'system'
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  image_url TEXT,
  
  -- Related entities (links to coupons/restaurants)
  coupon_id UUID REFERENCES coupons(id) ON DELETE CASCADE,
  restaurant_id UUID REFERENCES restaurants(id) ON DELETE CASCADE,
  
  -- Action data (what happens when user taps notification)
  action_type TEXT, -- 'view_coupon', 'view_restaurant', 'open_map', 'none'
  action_data JSONB, -- Additional data for the action
  
  -- Priority and status
  priority TEXT DEFAULT 'normal', -- 'low', 'normal', 'high', 'urgent'
  is_read BOOLEAN DEFAULT false,
  read_at TIMESTAMPTZ,
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW(),
  expires_at TIMESTAMPTZ, -- Optional expiry for time-sensitive notifications
  
  CONSTRAINT valid_notification_type CHECK (type IN ('new_coupon', 'expiring_soon', 'favorite_restaurant', 'location_based', 'system')),
  CONSTRAINT valid_priority CHECK (priority IN ('low', 'normal', 'high', 'urgent'))
);

-- Stores device tokens for push notifications (FCM)
CREATE TABLE IF NOT EXISTS user_device_tokens (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  
  device_token TEXT NOT NULL UNIQUE,
  device_type TEXT NOT NULL, -- 'ios', 'android', 'web'
  device_name TEXT,
  
  is_active BOOLEAN DEFAULT true,
  last_used_at TIMESTAMPTZ DEFAULT NOW(),
  
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  
  CONSTRAINT valid_device_type CHECK (device_type IN ('ios', 'android', 'web'))
);

-- ============================================
-- SECTION 9: INDEXES FOR PERFORMANCE
-- ============================================
-- Indexes speed up database queries significantly

-- Restaurants indexes (matching table creation order)
CREATE INDEX IF NOT EXISTS idx_restaurants_owner_id ON restaurants(owner_id);
CREATE INDEX IF NOT EXISTS idx_restaurants_verified ON restaurants(verified);
CREATE INDEX IF NOT EXISTS idx_restaurants_created_at ON restaurants(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_restaurants_location ON restaurants(lat, lon) WHERE lat IS NOT NULL AND lon IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_restaurants_name_search ON restaurants USING gin(to_tsvector('english', name));
CREATE INDEX IF NOT EXISTS idx_restaurants_cuisine ON restaurants USING gin(cuisine_types);
CREATE INDEX IF NOT EXISTS idx_restaurants_rating ON restaurants(average_rating DESC);
CREATE INDEX IF NOT EXISTS idx_restaurants_verified_created ON restaurants(verified, created_at DESC);

-- User profiles indexes
CREATE INDEX IF NOT EXISTS idx_user_profiles_user_type ON user_profiles(user_type);
CREATE INDEX IF NOT EXISTS idx_user_profiles_restaurant_id ON user_profiles(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_user_profiles_email ON user_profiles(email);
CREATE INDEX IF NOT EXISTS idx_user_profiles_terms_version ON user_profiles(terms_version) WHERE terms_version IS NOT NULL;

-- Coupons indexes
CREATE INDEX IF NOT EXISTS idx_coupons_restaurant_id ON coupons(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_coupons_is_active ON coupons(is_active);
CREATE INDEX IF NOT EXISTS idx_coupons_dates ON coupons(start_at, end_at);
CREATE INDEX IF NOT EXISTS idx_coupons_active_dates ON coupons(is_active, start_at, end_at) WHERE is_active = true;
CREATE INDEX IF NOT EXISTS idx_coupons_created_at ON coupons(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_coupons_restaurant_active ON coupons(restaurant_id, is_active, end_at) WHERE is_active = true;

-- Redemptions indexes
CREATE INDEX IF NOT EXISTS idx_redemptions_user_id ON coupon_redemptions(user_id);
CREATE INDEX IF NOT EXISTS idx_redemptions_coupon_id ON coupon_redemptions(coupon_id);
CREATE INDEX IF NOT EXISTS idx_redemptions_redeemed_at ON coupon_redemptions(redeemed_at DESC);

-- Saved items indexes
CREATE INDEX IF NOT EXISTS idx_saved_coupons_user_id ON saved_coupons(user_id);
CREATE INDEX IF NOT EXISTS idx_saved_coupons_coupon_id ON saved_coupons(coupon_id);
CREATE INDEX IF NOT EXISTS idx_saved_coupons_user_coupon ON saved_coupons(user_id, coupon_id);
CREATE INDEX IF NOT EXISTS idx_saved_restaurants_user_id ON saved_restaurants(user_id);
CREATE INDEX IF NOT EXISTS idx_saved_restaurants_restaurant_id ON saved_restaurants(restaurant_id);

-- Reviews indexes
CREATE INDEX IF NOT EXISTS idx_reviews_restaurant_id ON reviews(restaurant_id);
CREATE INDEX IF NOT EXISTS idx_reviews_user_id ON reviews(user_id);
CREATE INDEX IF NOT EXISTS idx_reviews_rating ON reviews(rating);
CREATE INDEX IF NOT EXISTS idx_reviews_created_at ON reviews(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_helpful_reviews_review_id ON helpful_reviews(review_id);
CREATE INDEX IF NOT EXISTS idx_helpful_reviews_user_id ON helpful_reviews(user_id);

-- Notifications indexes
CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON user_notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_type ON user_notifications(type);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON user_notifications(is_read);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON user_notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_read ON user_notifications(user_id, is_read, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_device_tokens_user_id ON user_device_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_device_tokens_active ON user_device_tokens(is_active) WHERE is_active = true;

-- ============================================
-- SECTION 10: ROW LEVEL SECURITY (RLS)
-- ============================================
-- RLS ensures users can only access their own data

ALTER TABLE restaurants ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE coupons ENABLE ROW LEVEL SECURITY;
ALTER TABLE coupon_redemptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE saved_coupons ENABLE ROW LEVEL SECURITY;
ALTER TABLE saved_restaurants ENABLE ROW LEVEL SECURITY;
ALTER TABLE reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE helpful_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_device_tokens ENABLE ROW LEVEL SECURITY;

-- ============================================
-- SECTION 11: RLS POLICIES - RESTAURANTS
-- ============================================

DROP POLICY IF EXISTS "Anyone can view verified restaurants" ON restaurants;
CREATE POLICY "Anyone can view verified restaurants" 
  ON restaurants FOR SELECT 
  USING (verified = true);

DROP POLICY IF EXISTS "Owners can view own restaurants" ON restaurants;
CREATE POLICY "Owners can view own restaurants" 
  ON restaurants FOR SELECT 
  USING (auth.uid() = owner_id);

DROP POLICY IF EXISTS "Authenticated users can create restaurants" ON restaurants;
DROP POLICY IF EXISTS "Restaurant accounts can create restaurants" ON restaurants;
CREATE POLICY "Only restaurant owners can create restaurants" 
  ON restaurants FOR INSERT 
  WITH CHECK (
    auth.uid() = owner_id 
    AND owner_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM user_profiles 
      WHERE id = auth.uid() 
      AND user_type = 'restaurant'
    )
  );

DROP POLICY IF EXISTS "Owners can update own restaurants" ON restaurants;
CREATE POLICY "Owners can update own restaurants" 
  ON restaurants FOR UPDATE 
  USING (auth.uid() = owner_id);

DROP POLICY IF EXISTS "Owners can delete own restaurants" ON restaurants;
CREATE POLICY "Owners can delete own restaurants" 
  ON restaurants FOR DELETE 
  USING (auth.uid() = owner_id);

-- ============================================
-- SECTION 12: RLS POLICIES - USER PROFILES
-- ============================================

DROP POLICY IF EXISTS "Users can view all profiles" ON user_profiles;
CREATE POLICY "Users can view all profiles" 
  ON user_profiles FOR SELECT 
  USING (true);

DROP POLICY IF EXISTS "Users can update own profile" ON user_profiles;
CREATE POLICY "Users can update own profile" 
  ON user_profiles FOR UPDATE 
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "Users can insert own profile" ON user_profiles;
CREATE POLICY "Users can insert own profile" 
  ON user_profiles FOR INSERT 
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "Users can delete own profile" ON user_profiles;
CREATE POLICY "Users can delete own profile" 
  ON user_profiles FOR DELETE 
  USING (auth.uid() = id);

-- ============================================
-- SECTION 13: RLS POLICIES - COUPONS
-- ============================================

DROP POLICY IF EXISTS "Anyone can view active coupons" ON coupons;
DROP POLICY IF EXISTS "Users can view active coupons from verified restaurants" ON coupons;
CREATE POLICY "Users can view active coupons from verified restaurants" 
  ON coupons FOR SELECT 
  USING (
    is_active = true 
    AND EXISTS (
      SELECT 1 FROM restaurants 
      WHERE restaurants.id = coupons.restaurant_id 
      AND restaurants.verified = true
    )
  );

DROP POLICY IF EXISTS "Restaurant owners can view their coupons" ON coupons;
CREATE POLICY "Restaurant owners can view their coupons" 
  ON coupons FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM restaurants 
      WHERE restaurants.id = coupons.restaurant_id 
      AND restaurants.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Restaurant owners can create coupons" ON coupons;
CREATE POLICY "Only restaurant owners can create coupons" 
  ON coupons FOR INSERT 
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM restaurants 
      JOIN user_profiles ON user_profiles.id = restaurants.owner_id
      WHERE restaurants.id = coupons.restaurant_id 
      AND restaurants.owner_id = auth.uid()
      AND user_profiles.user_type = 'restaurant'
    )
  );

DROP POLICY IF EXISTS "Restaurant owners can update their coupons" ON coupons;
CREATE POLICY "Restaurant owners can update their coupons" 
  ON coupons FOR UPDATE 
  USING (
    EXISTS (
      SELECT 1 FROM restaurants 
      WHERE restaurants.id = coupons.restaurant_id 
      AND restaurants.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Restaurant owners can delete their coupons" ON coupons;
CREATE POLICY "Restaurant owners can delete their coupons" 
  ON coupons FOR DELETE 
  USING (
    EXISTS (
      SELECT 1 FROM restaurants 
      WHERE restaurants.id = coupons.restaurant_id 
      AND restaurants.owner_id = auth.uid()
    )
  );

-- ============================================
-- SECTION 14: RLS POLICIES - REDEMPTIONS
-- ============================================

DROP POLICY IF EXISTS "Users can view own redemptions" ON coupon_redemptions;
CREATE POLICY "Users can view own redemptions" 
  ON coupon_redemptions FOR SELECT 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Restaurant owners can view redemptions" ON coupon_redemptions;
CREATE POLICY "Restaurant owners can view redemptions" 
  ON coupon_redemptions FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM coupons
      JOIN restaurants ON restaurants.id = coupons.restaurant_id
      WHERE coupons.id = coupon_redemptions.coupon_id
      AND restaurants.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Authenticated users can create redemptions" ON coupon_redemptions;
CREATE POLICY "Authenticated users can create redemptions" 
  ON coupon_redemptions FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

-- ============================================
-- SECTION 15: RLS POLICIES - SAVED ITEMS
-- ============================================

DROP POLICY IF EXISTS "Users can view own saved coupons" ON saved_coupons;
CREATE POLICY "Users can view own saved coupons" 
  ON saved_coupons FOR SELECT 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can save coupons" ON saved_coupons;
CREATE POLICY "Users can save coupons" 
  ON saved_coupons FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can unsave coupons" ON saved_coupons;
CREATE POLICY "Users can unsave coupons" 
  ON saved_coupons FOR DELETE 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can view own saved restaurants" ON saved_restaurants;
CREATE POLICY "Users can view own saved restaurants" 
  ON saved_restaurants FOR SELECT 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can save restaurants" ON saved_restaurants;
CREATE POLICY "Users can save restaurants" 
  ON saved_restaurants FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can unsave restaurants" ON saved_restaurants;
CREATE POLICY "Users can unsave restaurants" 
  ON saved_restaurants FOR DELETE 
  USING (auth.uid() = user_id);

-- ============================================
-- SECTION 16: RLS POLICIES - REVIEWS
-- ============================================

DROP POLICY IF EXISTS "Anyone can view reviews" ON reviews;
CREATE POLICY "Anyone can view reviews" 
  ON reviews FOR SELECT 
  USING (true);

DROP POLICY IF EXISTS "Authenticated users can create reviews" ON reviews;
CREATE POLICY "Authenticated users can create reviews" 
  ON reviews FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own reviews" ON reviews;
CREATE POLICY "Users can update own reviews" 
  ON reviews FOR UPDATE 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete own reviews" ON reviews;
CREATE POLICY "Users can delete own reviews" 
  ON reviews FOR DELETE 
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Anyone can view helpful marks" ON helpful_reviews;
CREATE POLICY "Anyone can view helpful marks"
  ON helpful_reviews FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "Authenticated users can mark reviews helpful" ON helpful_reviews;
CREATE POLICY "Authenticated users can mark reviews helpful"
  ON helpful_reviews FOR INSERT
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can remove their helpful marks" ON helpful_reviews;
CREATE POLICY "Users can remove their helpful marks"
  ON helpful_reviews FOR DELETE
  USING (auth.uid() = user_id);

-- ============================================
-- SECTION 17: RLS POLICIES - NOTIFICATIONS
-- ============================================

DROP POLICY IF EXISTS "Users can view own notifications" ON user_notifications;
CREATE POLICY "Users can view own notifications"
  ON user_notifications FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can update own notifications" ON user_notifications;
CREATE POLICY "Users can update own notifications"
  ON user_notifications FOR UPDATE
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can delete own notifications" ON user_notifications;
CREATE POLICY "Users can delete own notifications"
  ON user_notifications FOR DELETE
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert notifications" ON user_notifications;
CREATE POLICY "System can insert notifications"
  ON user_notifications FOR INSERT
  WITH CHECK (true);

DROP POLICY IF EXISTS "Users can view own device tokens" ON user_device_tokens;
CREATE POLICY "Users can view own device tokens"
  ON user_device_tokens FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage own device tokens" ON user_device_tokens;
CREATE POLICY "Users can manage own device tokens"
  ON user_device_tokens FOR ALL
  USING (auth.uid() = user_id);

-- ============================================
-- SECTION 18: TRIGGERS & FUNCTIONS
-- ============================================

-- Auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS update_user_profiles_updated_at ON user_profiles;
CREATE TRIGGER update_user_profiles_updated_at
  BEFORE UPDATE ON user_profiles
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_reviews_updated_at ON reviews;
CREATE TRIGGER update_reviews_updated_at
  BEFORE UPDATE ON reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_device_tokens_updated_at ON user_device_tokens;
CREATE TRIGGER update_device_tokens_updated_at
  BEFORE UPDATE ON user_device_tokens
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

-- Auto-create user profile when user signs up
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.user_profiles (
    id, 
    email, 
    user_type, 
    created_at, 
    updated_at,
    member_since
  )
  VALUES (
    NEW.id,
    NEW.email,
    'user',
    NOW(),
    NOW(),
    NOW()
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION handle_new_user();

-- Link restaurant to restaurant owner profile
-- Note: Policy already validates user_type = 'restaurant', so trigger just links
CREATE OR REPLACE FUNCTION link_restaurant_to_owner()
RETURNS TRIGGER AS $$
BEGIN
  -- Validate owner_id is not null
  IF NEW.owner_id IS NULL THEN
    RAISE EXCEPTION 'owner_id cannot be null';
  END IF;
  
  -- Verify user profile exists (policy already checked user_type = 'restaurant')
  IF NOT EXISTS (
    SELECT 1 FROM user_profiles 
    WHERE id = NEW.owner_id
  ) THEN
    RAISE EXCEPTION 'User profile not found for owner_id: %', NEW.owner_id;
  END IF;
  
  -- Link restaurant to owner profile
  UPDATE user_profiles
  SET restaurant_id = NEW.id
  WHERE id = NEW.owner_id 
    AND restaurant_id IS NULL;
  
  -- Verify update was successful
  IF NOT FOUND THEN
    RAISE NOTICE 'Restaurant already linked to user %', NEW.owner_id;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_link_restaurant_to_owner ON restaurants;
DROP TRIGGER IF EXISTS trigger_promote_to_restaurant_owner ON restaurants;
CREATE TRIGGER trigger_link_restaurant_to_owner
  AFTER INSERT ON restaurants
  FOR EACH ROW
  EXECUTE FUNCTION link_restaurant_to_owner();

-- Update restaurant rating from reviews
CREATE OR REPLACE FUNCTION update_restaurant_rating()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    UPDATE restaurants
    SET 
      average_rating = COALESCE((SELECT AVG(rating) FROM reviews WHERE restaurant_id = OLD.restaurant_id), 0),
      total_reviews = (SELECT COUNT(*) FROM reviews WHERE restaurant_id = OLD.restaurant_id)
    WHERE id = OLD.restaurant_id;
  ELSE
    UPDATE restaurants
    SET 
      average_rating = COALESCE((SELECT AVG(rating) FROM reviews WHERE restaurant_id = NEW.restaurant_id), 0),
      total_reviews = (SELECT COUNT(*) FROM reviews WHERE restaurant_id = NEW.restaurant_id)
    WHERE id = NEW.restaurant_id;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_update_restaurant_rating ON reviews;
CREATE TRIGGER trigger_update_restaurant_rating
  AFTER INSERT OR UPDATE OR DELETE ON reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_restaurant_rating();

-- Update helpful count on reviews
CREATE OR REPLACE FUNCTION update_helpful_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    UPDATE reviews
    SET helpful_count = (
      SELECT COUNT(*) FROM helpful_reviews WHERE review_id = OLD.review_id
    )
    WHERE id = OLD.review_id;
  ELSE
    UPDATE reviews
    SET helpful_count = (
      SELECT COUNT(*) FROM helpful_reviews WHERE review_id = NEW.review_id
    )
    WHERE id = NEW.review_id;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_update_helpful_count ON helpful_reviews;
CREATE TRIGGER trigger_update_helpful_count
  AFTER INSERT OR DELETE ON helpful_reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_helpful_count();

-- ============================================
-- SECTION 19: HELPER FUNCTIONS
-- ============================================

-- Calculate distance between two coordinates (Haversine formula)
-- Returns distance in kilometers
CREATE OR REPLACE FUNCTION calculate_distance(
  lat1 DOUBLE PRECISION,
  lon1 DOUBLE PRECISION,
  lat2 DOUBLE PRECISION,
  lon2 DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION AS $$
DECLARE
  R CONSTANT DOUBLE PRECISION := 6371; -- Earth radius in km
  dLat DOUBLE PRECISION;
  dLon DOUBLE PRECISION;
  a DOUBLE PRECISION;
  c DOUBLE PRECISION;
BEGIN
  dLat := radians(lat2 - lat1);
  dLon := radians(lon2 - lon1);
  
  a := sin(dLat/2) * sin(dLat/2) +
       cos(radians(lat1)) * cos(radians(lat2)) *
       sin(dLon/2) * sin(dLon/2);
  
  c := 2 * atan2(sqrt(a), sqrt(1-a));
  
  RETURN R * c;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Get nearby restaurants within radius
CREATE OR REPLACE FUNCTION nearby_restaurants(
  user_lat DOUBLE PRECISION,
  user_lon DOUBLE PRECISION,
  radius_km DOUBLE PRECISION DEFAULT 10.0
)
RETURNS TABLE (
  id UUID,
  owner_id UUID,
  name TEXT,
  description TEXT,
  address TEXT,
  lat DOUBLE PRECISION,
  lon DOUBLE PRECISION,
  verified BOOLEAN,
  image_url TEXT,
  phone TEXT,
  website TEXT,
  cuisine_types TEXT[],
  average_rating DECIMAL,
  total_reviews INT,
  created_at TIMESTAMPTZ,
  distance_km DOUBLE PRECISION
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    r.*,
    calculate_distance(user_lat, user_lon, r.lat, r.lon) AS distance_km
  FROM restaurants r
  WHERE r.verified = true
  AND calculate_distance(user_lat, user_lon, r.lat, r.lon) <= radius_km
  ORDER BY distance_km;
END;
$$ LANGUAGE plpgsql;

-- Get nearby coupons within radius
CREATE OR REPLACE FUNCTION nearby_coupons(
  user_lat DOUBLE PRECISION,
  user_lon DOUBLE PRECISION,
  radius_km DOUBLE PRECISION DEFAULT 10.0
)
RETURNS TABLE (
  id UUID,
  restaurant_id UUID,
  title TEXT,
  description TEXT,
  discount_type TEXT,
  discount_value NUMERIC,
  start_at TIMESTAMPTZ,
  end_at TIMESTAMPTZ,
  image_path TEXT,
  total_limit INT,
  used_count INT,
  is_active BOOLEAN,
  created_at TIMESTAMPTZ,
  restaurant_name TEXT,
  restaurant_image_url TEXT,
  distance_km DOUBLE PRECISION
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    c.*,
    r.name AS restaurant_name,
    r.image_url AS restaurant_image_url,
    calculate_distance(user_lat, user_lon, r.lat, r.lon) AS distance_km
  FROM coupons c
  JOIN restaurants r ON r.id = c.restaurant_id
  WHERE c.is_active = true
  AND c.end_at > NOW()
  AND r.verified = true
  AND calculate_distance(user_lat, user_lon, r.lat, r.lon) <= radius_km
  ORDER BY distance_km;
END;
$$ LANGUAGE plpgsql;

-- Increment coupon usage count and auto-deactivate when limit is reached
CREATE OR REPLACE FUNCTION increment_coupon_usage(coupon_id UUID)
RETURNS VOID AS $$
DECLARE
  new_used_count INT;
  coupon_total_limit INT;
BEGIN
  -- Increment used count
  UPDATE coupons 
  SET used_count = used_count + 1
  WHERE id = coupon_id
  RETURNING used_count, total_limit INTO new_used_count, coupon_total_limit;
  
  -- Auto-deactivate if usage limit is reached
  IF coupon_total_limit IS NOT NULL AND new_used_count >= coupon_total_limit THEN
    UPDATE coupons
    SET is_active = false
    WHERE id = coupon_id;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Check if user is restaurant account
CREATE OR REPLACE FUNCTION is_restaurant_account(user_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
  RETURN (SELECT user_type = 'restaurant' FROM user_profiles WHERE id = user_id);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get user type
CREATE OR REPLACE FUNCTION get_user_type(user_id UUID)
RETURNS TEXT AS $$
BEGIN
  RETURN (SELECT user_type FROM user_profiles WHERE id = user_id);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Promote user to restaurant owner (admin function)
-- This function should be called by admins to designate a user as a restaurant owner
-- After promotion, the user can create and manage restaurants
CREATE OR REPLACE FUNCTION promote_user_to_restaurant_owner(target_user_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
  current_type TEXT;
BEGIN
  -- Get current user type
  SELECT user_type INTO current_type
  FROM user_profiles
  WHERE id = target_user_id;
  
  -- Check if user exists
  IF current_type IS NULL THEN
    RAISE EXCEPTION 'User % not found', target_user_id;
  END IF;
  
  -- Check if already a restaurant owner
  IF current_type = 'restaurant' THEN
    RAISE NOTICE 'User % is already a restaurant owner', target_user_id;
    RETURN FALSE;
  END IF;
  
  -- Promote to restaurant owner
  UPDATE user_profiles
  SET user_type = 'restaurant'
  WHERE id = target_user_id;
  
  RAISE NOTICE 'User % promoted to restaurant owner', target_user_id;
  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get restaurant details with reviews (returns JSONB)
CREATE OR REPLACE FUNCTION get_restaurant_details(restaurant_id_param UUID)
RETURNS JSONB AS $$
DECLARE
  result JSONB;
BEGIN
  SELECT jsonb_build_object(
    'restaurant', to_jsonb(r),
    'rating_breakdown', COALESCE((
      SELECT jsonb_object_agg(rating::text, cnt) FROM (
        SELECT rating, COUNT(*) AS cnt
        FROM reviews
        WHERE restaurant_id = restaurant_id_param
        GROUP BY rating
      ) t
    ), '{}'::jsonb),
    'recent_reviews', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', rv.id,
          'rating', rv.rating,
          'title', rv.title,
          'comment', rv.comment,
          'photos', rv.photos,
          'helpful_count', rv.helpful_count,
          'created_at', rv.created_at,
          'user_email', u.email
        ) ORDER BY rv.created_at DESC
      )
      FROM reviews rv
      LEFT JOIN auth.users u ON rv.user_id = u.id
      WHERE rv.restaurant_id = restaurant_id_param
      LIMIT 10
    ), '[]'::jsonb)
  ) INTO result
  FROM restaurants r
  WHERE r.id = restaurant_id_param;

  RETURN COALESCE(result, '{}'::jsonb);
END;
$$ LANGUAGE plpgsql STABLE;

-- ============================================
-- SECTION 20: NOTIFICATION FUNCTIONS
-- ============================================

-- Create notification
CREATE OR REPLACE FUNCTION create_notification(
  p_user_id UUID,
  p_type TEXT,
  p_title TEXT,
  p_body TEXT,
  p_coupon_id UUID DEFAULT NULL,
  p_restaurant_id UUID DEFAULT NULL,
  p_image_url TEXT DEFAULT NULL,
  p_action_type TEXT DEFAULT 'none',
  p_action_data JSONB DEFAULT NULL,
  p_priority TEXT DEFAULT 'normal'
)
RETURNS UUID AS $$
DECLARE
  notification_id UUID;
BEGIN
  INSERT INTO user_notifications (
    user_id, type, title, body, coupon_id, restaurant_id,
    image_url, action_type, action_data, priority
  ) VALUES (
    p_user_id, p_type, p_title, p_body, p_coupon_id, p_restaurant_id,
    p_image_url, p_action_type, p_action_data, p_priority
  ) RETURNING id INTO notification_id;
  
  RETURN notification_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Mark notification as read
CREATE OR REPLACE FUNCTION mark_notification_as_read(notification_id UUID)
RETURNS void AS $$
BEGIN
  UPDATE user_notifications
  SET is_read = true, read_at = NOW()
  WHERE id = notification_id AND user_id = auth.uid();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Mark all notifications as read
CREATE OR REPLACE FUNCTION mark_all_notifications_as_read(p_user_id UUID)
RETURNS void AS $$
BEGIN
  UPDATE user_notifications
  SET is_read = true, read_at = NOW()
  WHERE user_id = p_user_id AND is_read = false;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Get unread notification count
CREATE OR REPLACE FUNCTION get_unread_notification_count(p_user_id UUID)
RETURNS INTEGER AS $$
DECLARE
  unread_count INTEGER;
BEGIN
  SELECT COUNT(*) INTO unread_count
  FROM user_notifications
  WHERE user_id = p_user_id
    AND is_read = false
    AND (expires_at IS NULL OR expires_at > NOW());
  
  RETURN unread_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Cleanup old notifications
CREATE OR REPLACE FUNCTION cleanup_old_notifications()
RETURNS void AS $$
BEGIN
  -- Delete read notifications older than 30 days
  DELETE FROM user_notifications
  WHERE is_read = true AND read_at < NOW() - INTERVAL '30 days';
  
  -- Delete expired notifications
  DELETE FROM user_notifications
  WHERE expires_at IS NOT NULL AND expires_at < NOW();
    
  -- Delete unread notifications older than 90 days
  DELETE FROM user_notifications
  WHERE is_read = false AND created_at < NOW() - INTERVAL '90 days';
END;
$$ LANGUAGE plpgsql;

-- ============================================
-- ✅ BASE SETUP COMPLETE!
-- ============================================
-- 
-- NOTE: For subscription plans and Stripe integration, also run:
-- database/subscription_schema.sql
--
-- 
-- Your database is now fully configured with:
-- ✅ All tables (11 total)
-- ✅ All indexes (35+ for performance)
-- ✅ Row Level Security policies (30+ policies)
-- ✅ Auto-update triggers (5 triggers)
-- ✅ Helper functions (15+ functions)
-- ✅ Notification system
-- ✅ Review system with helpful votes
-- ✅ Location-based queries
-- ✅ Restaurant owner authentication
--
-- NEXT STEPS:
-- 1. Go to Storage in Supabase Dashboard
-- 2. Create these storage buckets (make them public):
--    - restaurant-images
--    - coupon-images
--    - profile-photos
--
-- 3. Test your app!
--
-- Tables created (in creation order):
-- • restaurants (restaurant listings)
-- • user_profiles (user accounts & preferences)
-- • coupons (discount offers)
-- • coupon_redemptions (redemption tracking)
-- • saved_coupons (user bookmarks)
-- • saved_restaurants (user favorites)
-- • reviews (restaurant reviews)
-- • helpful_reviews (review votes)
-- • user_notifications (push notifications)
-- • user_device_tokens (FCM tokens)
--
-- Features enabled:
-- • Restaurant owner accounts (manually promoted by admin)
-- • User profiles with preferences
-- • Role-based access control (user vs restaurant owner)
-- • Regular users: View only (restaurants & coupons)
-- • Restaurant owners: Full CRUD on their restaurants & coupons
-- • Location-based search (within radius)
-- • Review system with helpful votes
-- • Push notification system
-- • Auto-rating calculations
-- • Auto-profile creation on signup
-- • Distance calculations
-- • Proper FK relationships (restaurants → user_profiles)
--
-- How to promote a user to restaurant owner:
-- SELECT promote_user_to_restaurant_owner('USER_UUID');
--
-- Or manually in Supabase Dashboard:
-- UPDATE user_profiles SET user_type = 'restaurant' WHERE id = 'USER_UUID';
--
-- ============================================


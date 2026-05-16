-- ============================================
-- REMOVE REVIEWS FEATURE - Database Migration
-- ============================================
-- This script removes all review-related tables, triggers, functions, and policies
-- Run this in Supabase SQL Editor to completely remove the reviews feature

-- ============================================
-- STEP 1: Drop Triggers
-- ============================================

-- Drop trigger that updates restaurant rating from reviews
DROP TRIGGER IF EXISTS trigger_update_restaurant_rating ON reviews;

-- Drop trigger that updates helpful count
DROP TRIGGER IF EXISTS trigger_update_helpful_count ON helpful_reviews;

-- Drop trigger that updates reviews updated_at
DROP TRIGGER IF EXISTS update_reviews_updated_at ON reviews;

-- ============================================
-- STEP 2: Drop RLS Policies
-- ============================================

-- Drop policies on helpful_reviews table
DROP POLICY IF EXISTS "Anyone can view helpful marks" ON helpful_reviews;
DROP POLICY IF EXISTS "Authenticated users can mark reviews helpful" ON helpful_reviews;
DROP POLICY IF EXISTS "Users can remove their helpful marks" ON helpful_reviews;

-- Drop policies on reviews table
DROP POLICY IF EXISTS "Anyone can view reviews" ON reviews;
DROP POLICY IF EXISTS "Authenticated users can create reviews" ON reviews;
DROP POLICY IF EXISTS "Users can update own reviews" ON reviews;
DROP POLICY IF EXISTS "Users can delete own reviews" ON reviews;

-- ============================================
-- STEP 3: Drop Indexes
-- ============================================

DROP INDEX IF EXISTS idx_reviews_restaurant_id;
DROP INDEX IF EXISTS idx_reviews_user_id;
DROP INDEX IF EXISTS idx_reviews_rating;
DROP INDEX IF EXISTS idx_reviews_created_at;
DROP INDEX IF EXISTS idx_helpful_reviews_review_id;
DROP INDEX IF EXISTS idx_helpful_reviews_user_id;

-- ============================================
-- STEP 4: Drop Tables
-- ============================================
-- Note: helpful_reviews will be automatically dropped due to CASCADE
-- when reviews table is dropped

DROP TABLE IF EXISTS helpful_reviews CASCADE;
DROP TABLE IF EXISTS reviews CASCADE;

-- ============================================
-- STEP 5: Optional - Remove Review Columns from Restaurants
-- ============================================
-- Uncomment these if you want to remove average_rating and total_reviews columns
-- from restaurants table as well

-- ALTER TABLE restaurants DROP COLUMN IF EXISTS average_rating;
-- ALTER TABLE restaurants DROP COLUMN IF EXISTS total_reviews;

-- ============================================
-- STEP 6: Drop Functions (if any exist)
-- ============================================
-- Check for and drop any functions that reference reviews
-- Example: DROP FUNCTION IF EXISTS get_restaurant_with_reviews(...);

-- ============================================
-- VERIFICATION
-- ============================================
-- Run these queries to verify removal:

-- SELECT * FROM reviews; -- Should error: relation "reviews" does not exist
-- SELECT * FROM helpful_reviews; -- Should error: relation "helpful_reviews" does not exist

-- ============================================
-- NOTES
-- ============================================
-- 1. This migration is IRREVERSIBLE - all review data will be permanently deleted
-- 2. If you want to keep average_rating and total_reviews columns in restaurants table
--    (for potential future use), leave them as-is (they will just be 0 or NULL)
-- 3. If you want to completely remove rating columns, uncomment STEP 5 above
-- 4. Make sure to backup your database before running this migration


-- Migration: Add cover_image_url column to restaurants table
-- This column stores the hero/cover image URL used as background for coupon cards
-- Date: 2025-01-XX

-- Add cover_image_url column to restaurants table
ALTER TABLE restaurants 
ADD COLUMN IF NOT EXISTS cover_image_url TEXT;

-- Add comment to document the column
COMMENT ON COLUMN restaurants.cover_image_url IS 
'URL to the restaurant cover/hero image (16:9 aspect ratio) used as background for all coupon cards. Stored in Supabase Storage at restaurants/{restaurant_id}/cover_image.jpg';

-- Note: This column is nullable - restaurants without a cover image will use category-based fallback images


-- ============================================
-- MIGRATION: Add start_time and end_time to recurring_coupons
-- ============================================
-- This migration adds time window columns to the recurring_coupons table
-- to allow restaurants to specify when coupons can be redeemed each day.
--
-- Created: 2024-12-XX
-- ============================================

-- Add start_time and end_time columns to recurring_coupons table
ALTER TABLE recurring_coupons 
ADD COLUMN IF NOT EXISTS start_time TIME,
ADD COLUMN IF NOT EXISTS end_time TIME;

-- Add comment for documentation
COMMENT ON COLUMN recurring_coupons.start_time IS 'Start time for redemption window (HH:MM:SS format). Coupons can only be redeemed between start_time and end_time on the recurrence day.';
COMMENT ON COLUMN recurring_coupons.end_time IS 'End time for redemption window (HH:MM:SS format). Coupons can only be redeemed between start_time and end_time on the recurrence day.';


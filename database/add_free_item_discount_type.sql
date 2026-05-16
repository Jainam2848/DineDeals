-- ============================================
-- ADD 'free_item' TO DISCOUNT_TYPE CONSTRAINT
-- ============================================
-- This migration adds 'free_item' as a valid discount_type option
-- Run this in your Supabase SQL Editor

-- Drop the existing CHECK constraint
ALTER TABLE coupons 
DROP CONSTRAINT IF EXISTS coupons_discount_type_check;

-- Add the new CHECK constraint that includes 'free_item'
ALTER TABLE coupons 
ADD CONSTRAINT coupons_discount_type_check 
CHECK (discount_type IN ('percent', 'fixed', 'bogo', 'free_item'));

-- Verify the constraint was added
SELECT 
  conname AS constraint_name,
  pg_get_constraintdef(oid) AS constraint_definition
FROM pg_constraint
WHERE conrelid = 'coupons'::regclass
  AND conname = 'coupons_discount_type_check';


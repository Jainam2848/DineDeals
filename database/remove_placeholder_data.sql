-- Remove Placeholder/Test Coupon Data
-- Run this in Supabase SQL Editor to remove all placeholder/test coupons

-- Delete coupons that look like placeholders or test data
-- Adjust the conditions based on your placeholder coupon titles
DELETE FROM coupons 
WHERE 
  title ILIKE '%test%' 
  OR title ILIKE '%sample%'
  OR title ILIKE '%placeholder%'
  OR title ILIKE '%demo%'
  OR title ILIKE '%example%'
  OR description ILIKE '%test%'
  OR description ILIKE '%sample%'
  OR description ILIKE '%placeholder%';

-- Alternative: Delete ALL coupons if you want to start fresh
-- WARNING: This will delete ALL coupons including ones you created!
-- Uncomment the line below only if you want to delete everything:
-- DELETE FROM coupons;

-- Check remaining coupons
SELECT 
  c.id,
  c.title,
  c.is_active,
  c.end_at,
  r.name as restaurant_name,
  r.verified as restaurant_verified
FROM coupons c
LEFT JOIN restaurants r ON r.id = c.restaurant_id
ORDER BY c.created_at DESC;


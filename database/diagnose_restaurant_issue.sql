-- Diagnose why "T1" restaurant is not showing in the app
-- Run this in Supabase SQL Editor

-- Check if restaurant exists and its details
SELECT 
  id,
  name,
  owner_id,
  verified,
  created_at,
  address,
  lat,
  lon
FROM restaurants
WHERE name = 'T1'
ORDER BY created_at DESC;

-- Check all restaurants to see what's being returned
SELECT 
  id,
  name,
  owner_id,
  verified,
  created_at
FROM restaurants
ORDER BY created_at DESC
LIMIT 20;

-- Check if there are any RLS policies blocking access
-- (You'll need to check this in Supabase Dashboard -> Authentication -> Policies)

-- Check if the restaurant has all required fields
SELECT 
  id,
  name,
  CASE 
    WHEN name IS NULL OR name = '' THEN '❌ Missing name'
    WHEN address IS NULL OR address = '' THEN '❌ Missing address'
    WHEN lat IS NULL THEN '❌ Missing lat'
    WHEN lon IS NULL THEN '❌ Missing lon'
    ELSE '✅ All required fields present'
  END as status,
  address,
  lat,
  lon,
  verified
FROM restaurants
WHERE name = 'T1';


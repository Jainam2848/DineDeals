-- ============================================
-- DIAGNOSTIC: Check OAuth User Profile Creation
-- ============================================
-- Run this in Supabase SQL Editor to verify:
-- 1. The trigger exists and is enabled
-- 2. The function exists and is correct
-- 3. RLS policies allow profile creation
-- ============================================

-- Check 1: Verify trigger exists
SELECT 
  trigger_name,
  event_manipulation,
  event_object_table,
  action_statement,
  action_timing
FROM information_schema.triggers
WHERE trigger_name = 'on_auth_user_created'
  AND event_object_table = 'users'
  AND event_object_schema = 'auth';

-- Check 2: Verify function exists
SELECT 
  routine_name,
  routine_type,
  security_type,
  routine_definition
FROM information_schema.routines
WHERE routine_name = 'handle_new_user'
  AND routine_schema = 'public';

-- Check 3: Verify RLS is enabled on user_profiles
SELECT 
  schemaname,
  tablename,
  rowsecurity
FROM pg_tables
WHERE tablename = 'user_profiles'
  AND schemaname = 'public';

-- Check 4: Check RLS policies on user_profiles
SELECT 
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
FROM pg_policies
WHERE tablename = 'user_profiles'
  AND schemaname = 'public';

-- Check 5: Test if function can insert (should return true)
-- This simulates what happens when a new user signs up
DO $$
DECLARE
  test_user_id UUID := gen_random_uuid();
  test_email TEXT := 'test_oauth_' || extract(epoch from now())::text || '@example.com';
  insert_successful BOOLEAN := false;
BEGIN
  -- Try to insert a test profile (simulating what the trigger does)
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
      test_user_id,
      test_email,
      'user',
      NOW(),
      NOW(),
      NOW()
    );
    
    insert_successful := true;
    
    -- Clean up test data
    DELETE FROM public.user_profiles WHERE id = test_user_id;
    
    RAISE NOTICE '✅ Profile creation test: SUCCESS';
  EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '❌ Profile creation test: FAILED - %', SQLERRM;
    RAISE NOTICE 'Error details: %', SQLSTATE;
  END;
END $$;

-- Check 6: Verify trigger is actually attached to auth.users
SELECT 
  t.tgname AS trigger_name,
  t.tgenabled AS is_enabled,
  c.relname AS table_name,
  n.nspname AS schema_name,
  pg_get_triggerdef(t.oid) AS trigger_definition
FROM pg_trigger t
JOIN pg_class c ON t.tgrelid = c.oid
JOIN pg_namespace n ON c.relnamespace = n.oid
WHERE t.tgname = 'on_auth_user_created'
  AND n.nspname = 'auth'
  AND c.relname = 'users';

-- ============================================
-- EXPECTED RESULTS:
-- ============================================
-- Check 1: Should return 1 row with trigger details
-- Check 2: Should return 1 row with function details (SECURITY DEFINER)
-- Check 3: rowsecurity should be 't' (true)
-- Check 4: Should show policies including "Users can insert own profile"
-- Check 5: Should show "✅ Profile creation test: SUCCESS"
-- Check 6: Should return 1 row showing trigger is enabled ('O' = enabled)
-- ============================================
-- IF ANY CHECK FAILS:
-- ============================================
-- 1. If trigger is missing: Run master_setup.sql again
-- 2. If function is missing: Run master_setup.sql again
-- 3. If RLS blocks insertion: Check RLS policies
-- 4. If test fails: Check for constraint violations or permission issues
-- ============================================


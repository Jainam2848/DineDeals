-- ============================================
-- QUICK FIX: OAuth User Profile Creation
-- ============================================
-- Run this if the diagnostic showed missing trigger/function
-- This will recreate everything needed for OAuth user creation
-- ============================================

-- Step 1: Recreate the function that creates user profiles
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
    COALESCE(NEW.email, ''),  -- Handle NULL email from OAuth
    'user',
    NOW(),
    NOW(),
    NOW()
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Step 2: Drop and recreate the trigger
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION handle_new_user();

-- Step 3: Ensure RLS policy exists (allows users to insert their own profile)
DROP POLICY IF EXISTS "Users can insert own profile" ON user_profiles;
CREATE POLICY "Users can insert own profile" 
  ON user_profiles FOR INSERT 
  WITH CHECK (auth.uid() = id);

-- Step 4: Verify everything was created
SELECT 
  'Trigger Status' AS check_type,
  CASE 
    WHEN EXISTS (
      SELECT 1 FROM information_schema.triggers 
      WHERE trigger_name = 'on_auth_user_created' 
      AND event_object_table = 'users'
      AND event_object_schema = 'auth'
    ) THEN '✅ EXISTS'
    ELSE '❌ MISSING'
  END AS status
UNION ALL
SELECT 
  'Function Status',
  CASE 
    WHEN EXISTS (
      SELECT 1 FROM information_schema.routines 
      WHERE routine_name = 'handle_new_user' 
      AND routine_schema = 'public'
      AND security_type = 'DEFINER'
    ) THEN '✅ EXISTS'
    ELSE '❌ MISSING'
  END
UNION ALL
SELECT 
  'RLS Policy Status',
  CASE 
    WHEN EXISTS (
      SELECT 1 FROM pg_policies 
      WHERE tablename = 'user_profiles' 
      AND policyname = 'Users can insert own profile'
    ) THEN '✅ EXISTS'
    ELSE '❌ MISSING'
  END;

-- ============================================
-- EXPECTED RESULT:
-- ============================================
-- You should see 3 rows, all showing "✅ EXISTS"
-- ============================================
-- If you see "❌ MISSING" for any:
-- ============================================
-- 1. Check Supabase logs for errors
-- 2. Verify you have permission to create triggers
-- 3. Try running each step individually
-- ============================================


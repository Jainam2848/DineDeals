-- ============================================
-- FIX: OAuth User Profile Creation Issue
-- ============================================
-- This fixes the trigger and creates missing profiles for users
-- who were created via OAuth but don't have profiles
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

-- Step 4: Create missing profiles for existing users
-- This fixes users who were created via OAuth but don't have profiles
DO $$
DECLARE
  missing_user RECORD;
  created_count INT := 0;
BEGIN
  FOR missing_user IN
    SELECT au.id, COALESCE(au.email, '') as email
    FROM auth.users au
    WHERE NOT EXISTS (
      SELECT 1 FROM public.user_profiles up WHERE up.id = au.id
    )
    ORDER BY au.created_at DESC
    LIMIT 100  -- Process in batches to avoid timeout
  LOOP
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
        missing_user.id,
        missing_user.email,
        'user',
        NOW(),
        NOW(),
        NOW()
      )
      ON CONFLICT (id) DO NOTHING;
      
      created_count := created_count + 1;
      RAISE NOTICE 'Created profile for user: % (email: %)', missing_user.id, missing_user.email;
    EXCEPTION WHEN OTHERS THEN
      RAISE NOTICE 'Failed to create profile for user %: %', missing_user.id, SQLERRM;
    END;
  END LOOP;
  
  RAISE NOTICE 'Total profiles created: %', created_count;
END $$;

-- Step 5: Verify the fix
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
  'Users Without Profiles',
  COUNT(*)::TEXT
FROM auth.users au
WHERE NOT EXISTS (
  SELECT 1 FROM public.user_profiles up WHERE up.id = au.id
);


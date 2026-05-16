# OAuth Database Troubleshooting Guide

## 🔍 The Issue

When users sign in with Google OAuth, the authentication might succeed, but the user profile might not be created automatically. This can cause the app to fail when trying to load the user profile.

## ✅ How It Should Work

1. User signs in with Google
2. Supabase creates user in `auth.users` table
3. **Database trigger automatically creates profile** in `user_profiles` table
4. App loads the profile and user is logged in

## 🔧 Database Components Required

### 1. Trigger: `on_auth_user_created`
- **Location:** `auth.users` table
- **When:** After INSERT on `auth.users`
- **What it does:** Automatically calls `handle_new_user()` function

### 2. Function: `handle_new_user()`
- **What it does:** Creates a profile in `user_profiles` table
- **Security:** Uses `SECURITY DEFINER` to bypass RLS
- **Default:** Sets `user_type = 'user'`

### 3. RLS Policy: "Users can insert own profile"
- **What it does:** Allows users to insert their own profile
- **Required:** For the trigger to work

## 🧪 How to Diagnose

### Step 1: Run Diagnostic SQL

1. Go to **Supabase Dashboard** → **SQL Editor**
2. Open `database/check_oauth_user_creation.sql`
3. Copy and paste the entire script
4. Click **"Run"**
5. Check the results

### Step 2: Check Results

**✅ All Good If:**
- Trigger exists and is enabled
- Function exists with `SECURITY DEFINER`
- RLS is enabled on `user_profiles`
- Test profile creation succeeds

**❌ Problem If:**
- Trigger is missing
- Function is missing
- RLS test fails
- Any error messages appear

## 🔧 Common Issues & Fixes

### Issue 1: Trigger Missing

**Symptoms:**
- Users sign in successfully
- But no profile is created
- App shows "Profile not found" error

**Fix:**
```sql
-- Run this in Supabase SQL Editor
-- From database/master_setup.sql, lines 687-716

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
```

### Issue 2: RLS Policy Missing

**Symptoms:**
- Trigger exists but fails silently
- Profile creation fails with permission error

**Fix:**
```sql
-- Ensure RLS policy exists
DROP POLICY IF EXISTS "Users can insert own profile" ON user_profiles;
CREATE POLICY "Users can insert own profile" 
  ON user_profiles FOR INSERT 
  WITH CHECK (auth.uid() = id);
```

### Issue 3: Function Security Issue

**Symptoms:**
- Trigger fires but function fails
- Permission denied errors

**Fix:**
```sql
-- Ensure function uses SECURITY DEFINER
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
$$ LANGUAGE plpgsql SECURITY DEFINER;  -- ← This is critical!
```

### Issue 4: Email is NULL

**Symptoms:**
- Profile creation fails
- Constraint violation on email field

**Fix:**
The function should handle NULL emails:
```sql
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
    COALESCE(NEW.email, ''),  -- Handle NULL email
    'user',
    NOW(),
    NOW(),
    NOW()
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
```

## 🧪 Manual Test

### Test OAuth User Creation:

1. **Sign in with Google** in your app
2. **Check Supabase Dashboard:**
   - Go to **Authentication** → **Users**
   - Find the new user
   - Note the user ID

3. **Check Profile:**
   - Go to **Table Editor** → **user_profiles**
   - Search for the user ID
   - Profile should exist

4. **If Profile is Missing:**
   - Run the diagnostic SQL script
   - Check for errors
   - Fix any issues found
   - Re-run `master_setup.sql` if needed

## 🔍 Check Supabase Logs

1. Go to **Supabase Dashboard** → **Logs** → **Postgres Logs**
2. Filter for errors around the time of OAuth sign-in
3. Look for:
   - Trigger execution errors
   - Function errors
   - RLS policy violations
   - Constraint violations

## ✅ Quick Fix: Re-run Master Setup

If you're not sure what's wrong, the safest fix is to re-run the master setup:

1. Go to **Supabase Dashboard** → **SQL Editor**
2. Open `database/master_setup.sql`
3. Copy the entire file
4. Paste into SQL Editor
5. Click **"Run"**

This will:
- Recreate the trigger if missing
- Recreate the function if missing
- Fix any RLS policies
- Ensure everything is configured correctly

**Note:** This is safe to run multiple times - it uses `DROP IF EXISTS` and `CREATE OR REPLACE`.

## 📝 Verification Checklist

After fixing, verify:

- [ ] Trigger `on_auth_user_created` exists on `auth.users`
- [ ] Function `handle_new_user()` exists with `SECURITY DEFINER`
- [ ] RLS is enabled on `user_profiles` table
- [ ] Policy "Users can insert own profile" exists
- [ ] Test OAuth sign-in creates profile automatically
- [ ] Check Supabase logs for any errors

## 🚨 Still Not Working?

If the trigger and function are correct but profiles still aren't created:

1. **Check Supabase Logs** for specific error messages
2. **Verify user_profiles table structure** matches the function
3. **Test manually:** Try inserting a profile directly in SQL Editor
4. **Check constraints:** Ensure no foreign key or check constraints are blocking

## 📚 Related Files

- `database/master_setup.sql` - Full database setup (includes trigger)
- `database/check_oauth_user_creation.sql` - Diagnostic script
- `lib/services/shared/supabase_service.dart` - OAuth implementation

---

**Need more help?** Check the Supabase logs and share the specific error message you're seeing.


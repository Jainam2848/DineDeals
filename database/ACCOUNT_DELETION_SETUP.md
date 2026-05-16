# Account Deletion Setup Guide

## ✅ What You've Done

You've created the database function that deletes both the user profile AND the auth user. This is correct!

## 🔍 Verification Steps

After running the SQL function in Supabase, verify it works:

### 1. Check Function Exists
Run this in Supabase SQL Editor:
```sql
SELECT routine_name, routine_type 
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_name = 'delete_user_account';
```

You should see the function listed.

### 2. Check Permissions
```sql
SELECT grantee, privilege_type 
FROM information_schema.routine_privileges 
WHERE routine_schema = 'public' 
AND routine_name = 'delete_user_account';
```

You should see `authenticated` with `EXECUTE` privilege.

### 3. Test Account Deletion
1. Create a test account
2. Delete it using the app
3. Try to log in with the same credentials
4. **Expected result**: Login should fail (user doesn't exist)

## ⚠️ Important Notes

1. **SECURITY DEFINER**: The function uses `SECURITY DEFINER` which allows it to delete from `auth.users` even though regular users can't normally access that table.

2. **Cascade Deletion**: When the profile is deleted, it automatically cascades to:
   - Restaurants (and their coupons)
   - Saved coupons/restaurants
   - Notifications
   - Redemption history
   - Device tokens

3. **Auth User Deletion**: Deleting from `auth.users` prevents the user from logging in again with the same credentials.

4. **No Auto-Creation**: Since the auth user is deleted, they can't log in, so the auto-profile creation won't trigger.

## 🐛 Troubleshooting

### If login still works after deletion:
- Check if the function actually ran (see verification step 1)
- Check if there are any errors in Supabase logs
- Verify the function has `SET search_path = public, auth`

### If you get permission errors:
- Make sure the function has `SECURITY DEFINER`
- Make sure `GRANT EXECUTE` was run successfully

### If deletion fails with foreign key constraint errors:
- **Error**: `violates foreign key constraint "coupon_redemptions_user_id_fkey"`
- **Cause**: Some tables reference `auth.users` directly without `ON DELETE CASCADE`
- **Solution**: The function now deletes these records first:
  - `coupon_redemptions` (redemption history)
  - `saved_coupons` (saved coupons)
  - `saved_restaurants` (saved restaurants)
- **Note**: Make sure you're using the latest version of the function that deletes these tables first

### If deletion fails for other reasons:
- Check Supabase logs for detailed error messages
- Verify RLS policies allow profile deletion
- Check that the user is authenticated when calling the function
- Ensure the function deletes records in the correct order:
  1. Tables that reference `auth.users` directly (without CASCADE)
  2. User profile (cascades to restaurant-related data)
  3. Auth user (last step)

## ✅ You're All Set!

Once you've run the SQL function in Supabase, the account deletion should work completely:
- ✅ Profile deleted
- ✅ Auth user deleted  
- ✅ All related data deleted (cascade)
- ✅ User cannot log in again

No additional steps needed in Supabase!


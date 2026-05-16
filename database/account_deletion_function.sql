-- ============================================
-- ACCOUNT DELETION FUNCTION
-- ============================================
-- This function handles COMPLETE account deletion
-- It deletes both the user profile AND the auth user
-- Profile deletion cascades to all related data:
-- - Restaurants (and their coupons)
-- - Saved coupons/restaurants
-- - Notifications
-- - Redemption history
-- - All other related data via CASCADE constraints

CREATE OR REPLACE FUNCTION delete_user_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  user_uuid UUID;
BEGIN
  -- Get current authenticated user ID
  user_uuid := auth.uid();
  
  IF user_uuid IS NULL THEN
    RAISE EXCEPTION 'User not authenticated';
  END IF;
  
  -- Delete related data that references auth.users directly (must be done first)
  -- Note: coupon_redemptions.user_id references auth.users directly without CASCADE
  DELETE FROM public.coupon_redemptions WHERE user_id = user_uuid;
  DELETE FROM public.saved_coupons WHERE user_id = user_uuid;
  DELETE FROM public.saved_restaurants WHERE user_id = user_uuid;
  
  -- Delete user profile (cascades to restaurant-related data)
  -- This will cascade delete:
  -- - Restaurants (via restaurants.owner_id ON DELETE CASCADE)
  -- - Coupons (via coupons.restaurant_id ON DELETE CASCADE when restaurant is deleted)
  -- - Notifications (via user_notifications.user_id ON DELETE CASCADE)
  -- - Device tokens (via user_device_tokens.user_id ON DELETE CASCADE)
  DELETE FROM public.user_profiles WHERE id = user_uuid;
  
  -- Delete auth user (prevents re-login)
  -- This requires SECURITY DEFINER to access auth schema
  -- Must be done last after all references are removed
  DELETE FROM auth.users WHERE id = user_uuid;
  
  -- Return success (void function)
  RETURN;
END;
$$;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION delete_user_account() TO authenticated;

-- ============================================
-- VERIFICATION
-- ============================================
-- Test the function (run as authenticated user):
-- SELECT delete_user_account();


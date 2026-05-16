-- Function to verify if a user exists in auth.users
-- This prevents auto-profile creation for deleted accounts
CREATE OR REPLACE FUNCTION user_exists_in_auth(user_uuid UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = auth, public
AS $$
BEGIN
  RETURN EXISTS (SELECT 1 FROM auth.users WHERE id = user_uuid);
END;
$$;

-- Grant execute to authenticated users
GRANT EXECUTE ON FUNCTION user_exists_in_auth(UUID) TO authenticated;

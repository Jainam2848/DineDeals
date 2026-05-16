-- Migration: Add Terms of Service version tracking to user_profiles table
-- This ensures terms acceptance is stored server-side and cannot be bypassed by clearing app data

-- Add terms_version column to track which version of terms the user accepted
ALTER TABLE user_profiles 
ADD COLUMN IF NOT EXISTS terms_version TEXT;

-- Add terms_approved_at column to track when terms were accepted
ALTER TABLE user_profiles 
ADD COLUMN IF NOT EXISTS terms_approved_at TIMESTAMPTZ;

-- Add index for faster queries on terms_version
CREATE INDEX IF NOT EXISTS idx_user_profiles_terms_version 
ON user_profiles(terms_version) 
WHERE terms_version IS NOT NULL;

-- Add comment for documentation
COMMENT ON COLUMN user_profiles.terms_version IS 'Version of Terms of Service that the user has accepted. NULL means user has not accepted terms.';
COMMENT ON COLUMN user_profiles.terms_approved_at IS 'Timestamp when the user accepted the Terms of Service. NULL means user has not accepted terms.';


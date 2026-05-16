# Terms of Service Version Tracking Migration

## Overview
This migration adds server-side tracking of Terms of Service acceptance to prevent users from bypassing terms acceptance by clearing app data.

## Database Migration

### Step 1: Run the SQL Migration

Execute the following SQL in your Supabase SQL Editor:

```sql
-- See: database/add_terms_version_columns.sql
```

Or run directly:

```sql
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
```

## How It Works

### 1. Terms Version Storage
- Terms acceptance is now stored in the `user_profiles` table with:
  - `terms_version`: The version of terms the user accepted (e.g., "1.0.0")
  - `terms_approved_at`: Timestamp when terms were accepted

### 2. Version Checking
- On login, the app checks if the user's stored `terms_version` matches the current app version (`TermsService.currentVersion`)
- If versions don't match (or user hasn't accepted terms), a Terms screen is shown
- Users cannot proceed until they accept the current version

### 3. Migration Support
- The system automatically migrates existing SharedPreferences-based approvals to the database
- Backward compatibility is maintained during the transition period

## Updating Terms Version

When you need to update the Terms of Service:

1. **Update the version constant** in `lib/services/shared/terms_service.dart`:
   ```dart
   static const String currentVersion = '1.1.0'; // Increment from 1.0.0
   ```

2. **All users will be required to re-accept** the terms on their next login

3. **The app will automatically**:
   - Detect the version mismatch
   - Show the Terms approval screen
   - Prevent access until terms are accepted

## Benefits

✅ **Server-side enforcement**: Terms acceptance cannot be bypassed by clearing app data
✅ **Version tracking**: Know exactly which version each user accepted
✅ **Legal compliance**: Ensures all users accept updated terms
✅ **Automatic enforcement**: No manual intervention needed when terms change

## Testing

1. **Test new user signup**: Should be prompted to accept terms
2. **Test existing user login**: Should work normally if terms version matches
3. **Test version update**: 
   - Change `currentVersion` in `TermsService`
   - Existing users should be prompted to re-accept on next login
4. **Test database migration**: Existing SharedPreferences approvals should migrate automatically


# Row Level Security (RLS) Policies Explained
**Simple Guide to All Security Policies**

---

## 📚 TABLE OF CONTENTS

1. [What is RLS?](#what-is-rls)
2. [Restaurants Policies](#restaurants-policies)
3. [User Profiles Policies](#user-profiles-policies)
4. [Coupons Policies](#coupons-policies)
5. [Coupon Redemptions Policies](#coupon-redemptions-policies)
6. [Saved Items Policies](#saved-items-policies)
7. [Reviews Policies](#reviews-policies)
8. [Notifications Policies](#notifications-policies)
9. [Quick Reference Table](#quick-reference-table)

**Total Policies: 36**

---

## 🔐 WHAT IS RLS?

**Row Level Security (RLS)** controls which rows users can access based on their identity. Instead of giving access to entire tables, RLS provides fine-grained control at the row level.

**Key Concepts:**
- **USING clause**: Determines which rows are visible (for SELECT)
- **WITH CHECK clause**: Validates data before INSERT/UPDATE
- **auth.uid()**: Returns the currently logged-in user's ID
- **Policy types**: SELECT, INSERT, UPDATE, DELETE, ALL

---

## 🏢 RESTAURANTS POLICIES (5 policies)

### **Policy 1: Anyone can view verified restaurants**
- **Who**: Everyone (including guests)
- **What**: View restaurants that are verified by admin
- **Why**: Public restaurant listings, search, map view
- **Note**: Unverified restaurants are hidden from public

### **Policy 2: Owners can view own restaurants**
- **Who**: Restaurant owners
- **What**: View their own restaurants (even if unverified)
- **Why**: Owners need to see their restaurant while waiting for admin approval
- **Use case**: Restaurant dashboard, edit restaurant page

### **Policy 3: Only restaurant owners can create restaurants**
- **Who**: Users with `user_type = 'restaurant'` (admin-promoted)
- **What**: Create new restaurants
- **Why**: Prevents spam/fake restaurants, ensures quality
- **Note**: Regular users cannot create restaurants

### **Policy 4: Owners can update own restaurants**
- **Who**: Restaurant owners (for their own restaurants only)
- **What**: Update restaurant information
- **Why**: Owners need to keep information current
- **Use case**: Edit name, description, hours, photos, location

### **Policy 5: Owners can delete own restaurants**
- **Who**: Restaurant owners (for their own restaurants only)
- **What**: Delete their restaurants
- **Why**: Gives owners control over their presence
- **Note**: Cascade deletes all related coupons, reviews, etc.

---

## 👤 USER PROFILES POLICIES (4 policies)

### **Policy 6: Users can view all profiles**
- **Who**: Everyone
- **What**: View any user profile
- **Why**: Show reviewer names, restaurant owner info, build trust
- **Note**: Sensitive data like email might be filtered in app

### **Policy 7: Users can update own profile**
- **Who**: Each user (for their own profile only)
- **What**: Update their own profile information
- **Why**: Users need to manage their account settings
- **Use case**: Edit name, photo, bio, notification preferences

### **Policy 8: Users can insert own profile**
- **Who**: Authenticated users
- **What**: Create their profile (usually auto-created by trigger)
- **Why**: Backup mechanism if auto-creation fails
- **Note**: Users can only create profiles for themselves

### **Policy 9: Users can delete own profile**
- **Who**: Each user (for their own profile only)
- **What**: Delete their account
- **Why**: User control, GDPR compliance (right to be forgotten)
- **Note**: Account deletion feature

---

## 🎟️ COUPONS POLICIES (5 policies)

### **Policy 10: Users can view active coupons from verified restaurants**
- **Who**: Everyone
- **What**: View active coupons from verified restaurants only
- **Why**: Quality control - only legitimate, active offers shown
- **Filters**: Coupon must be active AND restaurant must be verified

### **Policy 11: Restaurant owners can view their coupons**
- **Who**: Restaurant owners (for their own restaurant's coupons)
- **What**: View all their coupons (active or inactive)
- **Why**: Owners need to see all coupons for management
- **Use case**: Coupon dashboard, view expired coupons, analytics

### **Policy 12: Only restaurant owners can create coupons**
- **Who**: Restaurant owners (for their own restaurant only)
- **What**: Create new coupons
- **Why**: Prevents fake coupons, ensures only legitimate businesses create offers
- **Note**: Regular users cannot create coupons

### **Policy 13: Restaurant owners can update their coupons**
- **Who**: Restaurant owners (for their own restaurant's coupons)
- **What**: Edit coupon details
- **Why**: Flexible coupon management
- **Use case**: Change discount, update dates, activate/deactivate

### **Policy 14: Restaurant owners can delete their coupons**
- **Who**: Restaurant owners (for their own restaurant's coupons)
- **What**: Delete coupons
- **Why**: Remove expired/obsolete coupons, clean up list
- **Note**: Full control over coupon lifecycle

---

## 🎫 COUPON REDEMPTIONS POLICIES (3 policies)

### **Policy 15: Users can view own redemptions**
- **Who**: Each user (for their own redemptions only)
- **What**: View redemption history
- **Why**: Privacy - users only see their own data
- **Use case**: "My Savings" page, transaction log

### **Policy 16: Restaurant owners can view redemptions**
- **Who**: Restaurant owners (for their own restaurant's coupon redemptions)
- **What**: View who redeemed their coupons
- **Why**: Business insights, measure campaign effectiveness
- **Use case**: Analytics dashboard, track performance

### **Policy 17: Authenticated users can create redemptions**
- **Who**: All logged-in users
- **What**: Redeem coupons
- **Why**: Core app functionality
- **Note**: Users can only redeem for themselves

---

## 💾 SAVED ITEMS POLICIES (6 policies)

### **Saved Coupons (3 policies)**

**Policy 18: Users can view own saved coupons**
- **Who**: Each user (for their own saved items only)
- **What**: View bookmarked coupons
- **Use case**: "Saved Coupons" tab, favorites list

**Policy 19: Users can save coupons**
- **Who**: All authenticated users
- **What**: Bookmark coupons for later
- **Use case**: "Save" button, add to favorites

**Policy 20: Users can unsave coupons**
- **Who**: Each user (for their own saved items only)
- **What**: Remove coupons from saved list
- **Use case**: "Remove from Saved" button

### **Saved Restaurants (3 policies)**

**Policy 21: Users can view own saved restaurants**
- **Who**: Each user (for their own saved items only)
- **What**: View favorite restaurants
- **Use case**: "Saved Places" feature

**Policy 22: Users can save restaurants**
- **Who**: All authenticated users
- **What**: Bookmark restaurants
- **Use case**: "Save Restaurant" button

**Policy 23: Users can unsave restaurants**
- **Who**: Each user (for their own saved items only)
- **What**: Remove restaurants from saved list
- **Use case**: "Unsave" button

---

## ⭐ REVIEWS POLICIES (6 policies)

### **Reviews (4 policies)**

**Policy 24: Anyone can view reviews**
- **Who**: Everyone
- **What**: View all restaurant reviews
- **Why**: Transparency, social proof, trust building
- **Use case**: Restaurant detail page, review listings

**Policy 25: Authenticated users can create reviews**
- **Who**: All logged-in users
- **What**: Write reviews for restaurants
- **Why**: Prevents spam, accountability (reviews tied to accounts)
- **Note**: Must sign up first (no anonymous reviews)

**Policy 26: Users can update own reviews**
- **Who**: Each user (for their own reviews only)
- **What**: Edit their reviews
- **Why**: Allow corrections, keep reviews current
- **Use case**: "Edit Review" button, fix typos

**Policy 27: Users can delete own reviews**
- **Who**: Each user (for their own reviews only)
- **What**: Delete their reviews
- **Why**: User control, privacy option
- **Use case**: "Delete Review" button

### **Helpful Reviews (2 policies)**

**Policy 28: Anyone can view helpful marks**
- **Who**: Everyone
- **What**: See which reviews were marked helpful
- **Why**: Surface quality reviews, community curation
- **Use case**: Display helpful count, sort by most helpful

**Policy 29: Authenticated users can mark reviews helpful**
- **Who**: All logged-in users
- **What**: Vote up quality reviews
- **Why**: Community engagement, highlight useful reviews
- **Note**: Prevents anonymous voting

**Policy 30: Users can remove their helpful marks**
- **Who**: Each user (for their own votes only)
- **What**: Undo "helpful" vote
- **Why**: Allow vote changes, accurate counts
- **Use case**: "Undo Helpful" button

---

## 🔔 NOTIFICATIONS POLICIES (5 policies)

### **User Notifications (4 policies)**

**Policy 31: Users can view own notifications**
- **Who**: Each user (for their own notifications only)
- **What**: See their notification inbox
- **Why**: Privacy - no access to others' notifications
- **Use case**: Notification center, notification badges

**Policy 32: Users can update own notifications**
- **Who**: Each user (for their own notifications only)
- **What**: Mark notifications as read
- **Why**: Notification state management
- **Use case**: Mark as read, clear badge counts

**Policy 33: Users can delete own notifications**
- **Who**: Each user (for their own notifications only)
- **What**: Delete notifications
- **Why**: Inbox management, user control
- **Use case**: Clear all, delete individual notifications

**Policy 34: System can insert notifications**
- **Who**: Backend system/triggers/functions
- **What**: Create notifications for any user
- **Why**: System automation, background processes
- **Use case**: Auto-notifications, push notifications, admin notifications

### **Device Tokens (2 policies)**

**Policy 35: Users can view own device tokens**
- **Who**: Each user (for their own devices only)
- **What**: See registered devices
- **Why**: Privacy/security, device list visibility
- **Use case**: Device management page

**Policy 36: Users can manage own device tokens**
- **Who**: Each user (for their own devices only)
- **What**: Add/update/remove device tokens
- **Why**: Push notification setup, device management
- **Use case**: Register new device, remove old device, refresh token

---

## 📊 QUICK REFERENCE TABLE

| # | Policy Name | Table | Operation | Who Can Access |
|---|-------------|-------|-----------|----------------|
| 1 | Anyone can view verified restaurants | restaurants | SELECT | Public |
| 2 | Owners can view own restaurants | restaurants | SELECT | Owner Only |
| 3 | Only restaurant owners can create restaurants | restaurants | INSERT | Restaurant Type |
| 4 | Owners can update own restaurants | restaurants | UPDATE | Owner Only |
| 5 | Owners can delete own restaurants | restaurants | DELETE | Owner Only |
| 6 | Users can view all profiles | user_profiles | SELECT | Public |
| 7 | Users can update own profile | user_profiles | UPDATE | Self Only |
| 8 | Users can insert own profile | user_profiles | INSERT | Self Only |
| 9 | Users can delete own profile | user_profiles | DELETE | Self Only |
| 10 | Users can view active coupons from verified restaurants | coupons | SELECT | Public (Filtered) |
| 11 | Restaurant owners can view their coupons | coupons | SELECT | Owner Only |
| 12 | Only restaurant owners can create coupons | coupons | INSERT | Owner Only |
| 13 | Restaurant owners can update their coupons | coupons | UPDATE | Owner Only |
| 14 | Restaurant owners can delete their coupons | coupons | DELETE | Owner Only |
| 15 | Users can view own redemptions | coupon_redemptions | SELECT | Self Only |
| 16 | Restaurant owners can view redemptions | coupon_redemptions | SELECT | Owner Only |
| 17 | Authenticated users can create redemptions | coupon_redemptions | INSERT | Authenticated |
| 18 | Users can view own saved coupons | saved_coupons | SELECT | Self Only |
| 19 | Users can save coupons | saved_coupons | INSERT | Authenticated |
| 20 | Users can unsave coupons | saved_coupons | DELETE | Self Only |
| 21 | Users can view own saved restaurants | saved_restaurants | SELECT | Self Only |
| 22 | Users can save restaurants | saved_restaurants | INSERT | Authenticated |
| 23 | Users can unsave restaurants | saved_restaurants | DELETE | Self Only |
| 24 | Anyone can view reviews | reviews | SELECT | Public |
| 25 | Authenticated users can create reviews | reviews | INSERT | Authenticated |
| 26 | Users can update own reviews | reviews | UPDATE | Self Only |
| 27 | Users can delete own reviews | reviews | DELETE | Self Only |
| 28 | Anyone can view helpful marks | helpful_reviews | SELECT | Public |
| 29 | Authenticated users can mark reviews helpful | helpful_reviews | INSERT | Authenticated |
| 30 | Users can remove their helpful marks | helpful_reviews | DELETE | Self Only |
| 31 | Users can view own notifications | user_notifications | SELECT | Self Only |
| 32 | Users can update own notifications | user_notifications | UPDATE | Self Only |
| 33 | Users can delete own notifications | user_notifications | DELETE | Self Only |
| 34 | System can insert notifications | user_notifications | INSERT | System |
| 35 | Users can view own device tokens | user_device_tokens | SELECT | Self Only |
| 36 | Users can manage own device tokens | user_device_tokens | ALL | Self Only |

---

## 🔒 SECURITY LEVELS

### **Public Access** (Anyone can view)
- Verified restaurants
- Active coupons from verified restaurants
- User profiles
- Reviews
- Helpful marks

### **Authenticated Access** (Must be logged in)
- Save/bookmark items
- Write reviews
- Mark reviews helpful
- Redeem coupons

### **Owner Access** (Must own the resource)
- Manage own restaurant
- Create/manage coupons
- View redemptions
- Dashboard access

### **Self Access** (Your own data only)
- Profile management
- Notification management
- Device management
- Personal saves
- Personal redemptions

### **System Access** (Backend only)
- Create notifications
- Background tasks

---

## ✅ KEY PERMISSIONS SUMMARY

### **Regular Users CAN:**
- ✅ View verified restaurants
- ✅ View active coupons from verified restaurants
- ✅ Save/bookmark coupons and restaurants
- ✅ Write reviews
- ✅ Redeem coupons
- ✅ View their own data (redemptions, saves, notifications)

### **Regular Users CANNOT:**
- ❌ Create restaurants
- ❌ Create coupons
- ❌ View unverified restaurants (except in search)
- ❌ Access other users' private data

### **Restaurant Owners CAN:**
- ✅ Everything regular users can do PLUS:
- ✅ Create their own restaurant
- ✅ Create coupons for their restaurant
- ✅ View all their coupons (even inactive)
- ✅ View redemptions of their coupons
- ✅ Update/delete their restaurant and coupons

---

## 📝 BEST PRACTICES

1. **Principle of Least Privilege**: Users only get access they need
2. **Defense in Depth**: Multiple validation checks
3. **Privacy First**: Users can only see their own sensitive data
4. **Transparency**: Public data is openly accessible
5. **Owner Control**: Restaurant owners have full control over their data
6. **Quality Control**: Verification gates prevent spam

---

**Last Updated:** November 12, 2024  
**Total Policies:** 36  
**Total Tables with RLS:** 10

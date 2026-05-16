# App Testing Guide

A practical guide to test your restaurant coupon app thoroughly.

## 🚀 Getting Started

1. **Run the app:**
   ```bash
   flutter run --profile
   ```

2. **Open DevTools:**
   - Click the DevTools URL shown in terminal
   - Or visit: http://localhost:9101

---

## 📱 Functionality Tests

### 1. User Authentication

**Sign Up:**
- [ ] Create new account with email
- [ ] Select account type (User/Restaurant)
- [ ] Verify profile created automatically
- [ ] Check navigation to correct screen

**Login:**
- [ ] Login with existing account
- [ ] Verify correct screen based on user type
- [ ] Check session persists after app restart

**Sign Out:**
- [ ] Sign out from profile screen
- [ ] Verify navigation to login screen
- [ ] Check saved data is cleared

### 2. Account Deletion ⚠️ CRITICAL

**Test Steps:**
1. Create account and save some coupons
2. Bookmark several coupons on home screen
3. Delete account
4. Create new account with same email
5. Check home screen and saved coupons

**Expected Results:**
- ✅ No bookmarks showing on coupons
- ✅ Saved coupons list is empty
- ✅ Fresh profile created
- ✅ Navigation to login is smooth
- ✅ No stuck loading indicators

### 3. Home Screen

**Coupon List:**
- [ ] Scroll through coupon list smoothly
- [ ] Check images load properly
- [ ] Verify bookmark icons work correctly
- [ ] Test tapping coupons opens details
- [ ] Check filter/search functionality

**Performance:**
- [ ] Scroll is smooth (no lag)
- [ ] Images load progressively
- [ ] No memory warnings

### 4. Coupon Details

**Viewing:**
- [ ] Open coupon from home screen
- [ ] Verify all details display correctly
- [ ] Check countdown timer works
- [ ] Test bookmark button
- [ ] Test share functionality
- [ ] Verify QR code displays

**Redemption:**
- [ ] Scan QR code (mobile only)
- [ ] Verify redemption process
- [ ] Check redemption history updates

### 5. Search & Filters

**Basic Search:**
- [ ] Type in search bar
- [ ] Verify results update
- [ ] Check search is debounced (not too many API calls)

**Advanced Search:**
- [ ] Open advanced search
- [ ] Apply multiple filters
- [ ] Clear filters
- [ ] Verify results update correctly

### 6. Map Screen

**Location Features:**
- [ ] Open map screen
- [ ] Verify location permission request
- [ ] Check current location marker
- [ ] Verify restaurant markers display
- [ ] Test tapping restaurant markers
- [ ] Check distance calculations

### 7. Saved Items

**Saving Coupons:**
- [ ] Bookmark a coupon from home screen
- [ ] Verify bookmark icon changes
- [ ] Check coupon appears in Saved screen
- [ ] Unbookmark and verify removal

**Saving Restaurants:**
- [ ] Save a restaurant
- [ ] Verify it appears in saved list
- [ ] Unsave and verify removal

### 8. Restaurant Dashboard (Owner)

**Restaurant Management:**
- [ ] Create new restaurant
- [ ] Upload restaurant image
- [ ] Add address and location
- [ ] Verify restaurant appears in dashboard

**Coupon Management:**
- [ ] Create new coupon
- [ ] Edit existing coupon
- [ ] Delete coupon
- [ ] Verify changes reflect immediately

**Analytics:**
- [ ] Check dashboard stats update
- [ ] Verify redemption counts
- [ ] Check coupon performance metrics

---

## ⚡ Performance Tests

### Frame Rate (FPS)

**How to Test:**
1. Open DevTools → Performance tab
2. Start recording
3. Scroll through home screen rapidly
4. Navigate between screens
5. Stop recording

**Expected:**
- ✅ FPS stays above 50 (target: 60)
- ✅ No jank or stuttering
- ✅ Smooth animations

### Memory Usage

**How to Test:**
1. Open DevTools → Memory tab
2. Take initial memory snapshot
3. Navigate through app extensively (10+ screens)
4. Delete account and create new one
5. Take final memory snapshot

**Expected:**
- ✅ Memory doesn't continuously grow
- ✅ Memory releases after navigation
- ✅ No memory leaks detected

### Startup Time

**How to Test:**
1. Close app completely
2. Start stopwatch
3. Launch app
4. Stop when home screen appears

**Expected:**
- ✅ Cold start < 3 seconds
- ✅ No white screen flash
- ✅ Smooth initial animation

### Network Performance

**How to Test:**
1. Open DevTools → Network tab
2. Perform operations:
   - Load home screen
   - Search for coupons
   - Filter results
   - Upload image

**Expected:**
- ✅ API calls complete < 500ms
- ✅ No failed requests
- ✅ Images cached (no re-downloads)

---

## 🐛 Critical Bug Tests

### Test 1: Account Deletion & Bookmark Cleanup

**Steps:**
1. Create account
2. Bookmark 3-5 coupons on home screen
3. Save some restaurants
4. Delete account
5. Create new account with same email
6. Check home screen bookmarks
7. Check saved coupons list

**Expected:**
- ✅ No bookmarks showing on home screen coupons
- ✅ Saved coupons list is empty
- ✅ Fresh profile created

### Test 2: Navigation After Deletion

**Steps:**
1. Delete account
2. Watch navigation flow
3. Check for errors

**Expected:**
- ✅ Navigates to login smoothly
- ✅ No stuck loading indicators
- ✅ No errors in console

### Test 3: Provider Cache After Sign Out

**Steps:**
1. Bookmark a coupon
2. Sign out
3. Sign in with different account
4. Check home screen

**Expected:**
- ✅ No bookmarks from previous account
- ✅ Fresh state for new account

---

## 📊 Performance Benchmarks

| Test | Target | How to Check |
|------|--------|--------------|
| **FPS** | 60 FPS | DevTools Performance tab |
| **Memory** | < 200MB | DevTools Memory tab |
| **Startup** | < 3 seconds | Manual timing |
| **Navigation** | < 300ms | DevTools Timeline |
| **API Calls** | < 500ms | DevTools Network tab |

---

## ✅ Pre-Release Checklist

**Functionality:**
- [ ] Sign up works
- [ ] Login works
- [ ] Account deletion works completely
- [ ] Bookmarking works
- [ ] Search works
- [ ] Navigation is smooth

**Performance:**
- [ ] FPS > 50
- [ ] Memory stable (no leaks)
- [ ] No crashes
- [ ] Images load properly
- [ ] Network requests fast

**Critical:**
- [ ] No bookmarks after account deletion
- [ ] No memory leaks
- [ ] No stuck loading indicators
- [ ] Navigation works after deletion

---

## 🔧 Testing Tools

### Flutter DevTools
- **Performance Tab:** Check FPS, frame rendering
- **Memory Tab:** Monitor memory usage, find leaks
- **Network Tab:** Track API calls, timing
- **Inspector Tab:** View widget tree, check rebuilds

### Commands
```bash
# Run in profile mode (best for testing)
flutter run --profile

# Run in release mode (production-like)
flutter run --release

# Check app size
flutter build apk --release --analyze-size
```

---

## 📝 Test Report Template

**Date:** _______________
**Tester:** _______________
**Device:** _______________

**Functionality:**
- Sign up: ✅ / ❌
- Login: ✅ / ❌
- Account deletion: ✅ / ❌
- Bookmarking: ✅ / ❌
- Search: ✅ / ❌

**Performance:**
- FPS: _____ (target: 60)
- Memory: _____ MB (target: < 200MB)
- Startup: _____ seconds (target: < 3s)

**Issues Found:**
1. ________________
2. ________________
3. ________________

---

## 🚨 Common Issues to Watch

1. **Bookmarks showing after account deletion**
   - Check: Home screen coupon bookmarks
   - Should: Be cleared completely

2. **Memory continuously growing**
   - Check: DevTools Memory tab
   - Should: Stay stable after navigation

3. **Stuck loading indicators**
   - Check: After account deletion
   - Should: Navigate smoothly

4. **Slow scrolling**
   - Check: FPS during scrolling
   - Should: Stay above 50 FPS

5. **Images not loading**
   - Check: Network tab
   - Should: Cache properly

---

## 💡 Testing Tips

1. **Always test in profile mode** (`flutter run --profile`)
2. **Test on real devices**, not just emulators
3. **Test with realistic data** (not just 1-2 items)
4. **Test account deletion flow** thoroughly
5. **Check for memory leaks** by navigating extensively
6. **Test offline scenarios** (airplane mode)
7. **Test on different screen sizes**

---

## ✅ Success Criteria

Your app passes testing if:

- ✅ All functionality works as expected
- ✅ FPS consistently > 50
- ✅ Memory usage stable (no leaks)
- ✅ No crashes or errors
- ✅ Account deletion works completely
- ✅ No bookmarks after account deletion
- ✅ Navigation is smooth
- ✅ Images load and cache properly
- ✅ Search and filters work correctly

---

**Happy Testing! 🎉**


# 🚀 Restaurant Coupons App - Setup Instructions

## ✅ Phase 1 Complete: Foundation Setup

You've successfully set up the foundation of the Restaurant Coupons app!

### What's Been Created:

#### 📁 Project Structure
```
lib/
├── core/
│   ├── constants/      # App constants (Supabase config, etc.)
│   ├── theme/          # Custom theme and styling
│   ├── utils/          # Validators and utilities
│   └── providers.dart  # Riverpod providers
├── features/
│   ├── auth/           # Login & Signup screens
│   ├── home/           # Home screen with navigation
│   ├── coupons/        # (Coming next)
│   ├── restaurants/    # (Coming next)
│   └── profile/        # (Coming next)
├── models/             # Data models (Coupon, Restaurant, etc.)
├── services/           # Backend services & repositories
├── widgets/            # Reusable widgets (CouponCard, etc.)
└── main.dart           # App entry point
```

#### ✨ Features Implemented:
- ✅ Clean architecture with feature-based structure
- ✅ Riverpod state management setup
- ✅ Beautiful custom theme (restaurant-themed colors)
- ✅ Supabase service integration
- ✅ Authentication screens (Login & Signup)
- ✅ Home screen with bottom navigation
- ✅ Data models (User, Restaurant, Coupon, Redemption)
- ✅ Repository pattern for API calls
- ✅ Reusable widgets (CouponCard)

---

## 🔧 Next Steps: Supabase Configuration

### 1. Create a Supabase Project

1. Go to [https://supabase.com](https://supabase.com)
2. Sign up or log in
3. Click "New Project"
4. Fill in:
   - **Name:** restaurant-coupons-app
   - **Database Password:** (choose a strong password)
   - **Region:** (choose closest to you)
5. Wait for project to be created (2-3 minutes)

### 2. Get Your Supabase Credentials

1. In your Supabase dashboard, click on your project
2. Go to **Settings** → **API**
3. Copy:
   - **Project URL** (looks like: `https://xxxxx.supabase.co`)
   - **anon public** key (starts with `eyJ...`)

### 3. Update App Constants

Open `lib/core/constants/app_constants.dart` and replace:

```dart
static const String supabaseUrl = 'YOUR_SUPABASE_URL';
static const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';
```

With your actual credentials.

### 4. Create Database Tables

In Supabase dashboard, go to **SQL Editor** and run this SQL:

```sql
-- Enable UUID extension
create extension if not exists "uuid-ossp";

-- User Profiles Table
create table user_profiles (
  id uuid references auth.users primary key,
  display_name text,
  email text,
  phone text,
  avatar_url text,
  created_at timestamptz default now()
);

-- Restaurants Table
create table restaurants (
  id uuid default uuid_generate_v4() primary key,
  owner_id uuid references auth.users not null,
  name text not null,
  description text,
  address text not null,
  lat double precision not null,
  lon double precision not null,
  verified boolean default false,
  image_url text,
  phone text,
  website text,
  cuisine_types text[],
  rating numeric,
  review_count int default 0,
  created_at timestamptz default now()
);

-- Coupons Table
create table coupons (
  id uuid default uuid_generate_v4() primary key,
  restaurant_id uuid references restaurants(id) on delete cascade not null,
  title text not null,
  description text,
  discount_type text not null check (discount_type in ('percent', 'fixed', 'bogo')),
  discount_value numeric not null,
  start_at timestamptz not null,
  end_at timestamptz not null,
  image_path text,
  total_limit int,
  used_count int default 0,
  is_active boolean default true,
  created_at timestamptz default now()
);

-- Coupon Redemptions Table
create table coupon_redemptions (
  id uuid default uuid_generate_v4() primary key,
  coupon_id uuid references coupons(id) on delete cascade not null,
  user_id uuid references auth.users not null,
  redeemed_at timestamptz default now(),
  redemption_method text check (redemption_method in ('qr', 'code', 'manual')),
  valid boolean default true
);

-- Create indexes for better performance
create index idx_restaurants_location on restaurants using gist (ll_to_earth(lat, lon));
create index idx_coupons_restaurant on coupons(restaurant_id);
create index idx_coupons_active on coupons(is_active, end_at);
create index idx_redemptions_user on coupon_redemptions(user_id);
create index idx_redemptions_coupon on coupon_redemptions(coupon_id);

-- Row Level Security (RLS)
alter table user_profiles enable row level security;
alter table restaurants enable row level security;
alter table coupons enable row level security;
alter table coupon_redemptions enable row level security;

-- Policies for user_profiles
create policy "Users can view all profiles" on user_profiles for select using (true);
create policy "Users can update own profile" on user_profiles for update using (auth.uid() = id);
create policy "Users can insert own profile" on user_profiles for insert with check (auth.uid() = id);

-- Policies for restaurants
create policy "Anyone can view verified restaurants" on restaurants for select using (verified = true);
create policy "Owners can view own restaurants" on restaurants for select using (auth.uid() = owner_id);
create policy "Authenticated users can create restaurants" on restaurants for insert with check (auth.uid() = owner_id);
create policy "Owners can update own restaurants" on restaurants for update using (auth.uid() = owner_id);

-- Policies for coupons
create policy "Anyone can view active coupons" on coupons for select using (is_active = true);
create policy "Restaurant owners can manage their coupons" on coupons for all using (
  exists (
    select 1 from restaurants 
    where restaurants.id = coupons.restaurant_id 
    and restaurants.owner_id = auth.uid()
  )
);

-- Policies for redemptions
create policy "Users can view own redemptions" on coupon_redemptions for select using (auth.uid() = user_id);
create policy "Users can create redemptions" on coupon_redemptions for insert with check (auth.uid() = user_id);
```

### 5. Create Storage Buckets

In Supabase dashboard, go to **Storage**:

1. Create bucket: `restaurant-images` (Public)
2. Create bucket: `coupon-images` (Public)
3. Create bucket: `menu-images` (Public)

---

## 🏃 Running the App

### Option 1: Android (Emulator or Device)
```powershell
flutter run
```

### Option 2: iOS (Mac only)
```powershell
flutter run
```

### Option 3: Web
```powershell
flutter run -d chrome
```

### Option 4: Windows
```powershell
flutter run -d windows
```

---

## 📱 Current Features You Can Test

1. **Login Screen** - Beautiful UI with email/password and Google sign-in
2. **Signup Screen** - User registration with validation
3. **Home Screen** - Bottom navigation with 5 tabs
4. **Coupon Cards** - Beautiful card design with images and discount badges

---

## 🎯 Next Development Phases

### Phase 2: Complete Main Features (Next)
- [ ] Restaurant details screen
- [ ] Coupon details & redemption screen
- [ ] Profile screen with user info
- [ ] Saved/bookmarked coupons
- [ ] Search functionality

### Phase 3: Advanced Features
- [ ] Location-based coupon search
- [ ] QR code generation & scanning
- [ ] Push notifications
- [ ] Restaurant owner dashboard
- [ ] Admin panel

### Phase 4: Polish & Deploy
- [ ] Add loading states and error handling
- [ ] Implement offline support
- [ ] Performance optimization
- [ ] Testing
- [ ] Deploy to stores

---

## 🐛 Troubleshooting

### Java/Gradle Error (Already Fixed!)
Your Java 17 is properly installed and configured. The Gradle build should work now.

### If You Get Dependency Errors
```powershell
flutter clean
flutter pub get
```

### If Supabase Connection Fails
1. Check your credentials in `app_constants.dart`
2. Make sure you've created the database tables
3. Check internet connection
4. Verify Supabase project is running

---

## 📚 Resources

- [Flutter Documentation](https://docs.flutter.dev/)
- [Supabase Documentation](https://supabase.com/docs)
- [Riverpod Documentation](https://riverpod.dev/)
- [Go Router Documentation](https://pub.dev/packages/go_router)

---

## 💡 Tips

1. **Hot Reload**: Press `r` in terminal while app is running to see changes instantly
2. **Hot Restart**: Press `R` for full restart
3. **Debug Mode**: Use VS Code's debug panel for breakpoints
4. **Flutter DevTools**: Run `flutter pub global activate devtools` then `flutter pub global run devtools`

---

## 🎉 You're All Set!

The foundation is ready. Configure Supabase, run the app, and let's continue building the remaining features!

**Need help?** Just ask me to continue with the next phase! 🚀

# 🍽️ Restaurant Coupons App

A comprehensive Flutter mobile application for discovering, managing, and redeeming restaurant coupons. Built with modern Flutter architecture, featuring a beautiful UI, secure authentication, and powerful search capabilities.

## ✨ Key Features

### 👤 User Features
- **🔐 Multi-Provider Authentication**
  - Email/Password authentication
  - Google Sign-In integration
  - Apple Sign-In support
  - Secure session management

- **🎫 Coupon Discovery**
  - Browse active coupons from verified restaurants
  - Advanced search with filters (cuisine, price, rating, distance)
  - Real-time search suggestions
  - Location-based coupon discovery
  - Save favorite coupons

- **📱 Interactive Features**
  - QR code scanning for coupon redemption
  - Map view with restaurant locations
  - Coupon countdown timers
  - Share coupons with friends
  - Push notifications for new deals

- **🏪 Restaurant Details**
  - View restaurant profiles
  - See ratings and reviews
  - Check operating hours
  - View menu and photos

### 🏢 Restaurant Owner Features
- **📊 Dashboard**
  - Analytics and insights
  - Coupon performance metrics
  - Customer engagement stats

- **🎫 Coupon Management**
  - Create coupons with advanced form
  - Edit and update existing coupons
  - Set discount types (Percentage, Fixed, BOGO)
  - Configure validity periods
  - Set usage limits
  - Real-time coupon preview

- **🏪 Restaurant Profile**
  - Manage restaurant information
  - Update hours and contact details
  - Upload photos and menus

## 🛠️ Tech Stack

### Core Technologies
- **Framework:** Flutter 3.9.2+
- **Language:** Dart 3.9.2+
- **Backend:** Supabase (PostgreSQL, Auth, Storage)
- **State Management:** Riverpod 2.5.1
- **Navigation:** GoRouter 14.2.0

### Key Packages
- **Authentication:** `supabase_flutter`, `flutter_secure_storage`
- **State Management:** `flutter_riverpod`
- **Location:** `geolocator`, `geocoding`, `flutter_map`
- **QR Code:** `qr_flutter`, `mobile_scanner`
- **Notifications:** `firebase_messaging`
- **UI/UX:** `cached_network_image`, `flutter_cache_manager`
- **Utilities:** `flutter_dotenv`, `intl`, `uuid`, `share_plus`

## 🚀 Getting Started

### Prerequisites
- Flutter SDK (^3.9.2 or higher)
- Dart SDK (included with Flutter)
- Android Studio / Xcode / VS Code with Flutter extensions
- Supabase Account ([Sign up free](https://supabase.com))
- Git

### Installation

1. **Clone the repository**
   ```bash
   git clone <your-repo-url>
   cd restaurantcoupon
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure Environment Variables**
   - Create a `.env` file in the project root:
     ```env
     SUPABASE_URL=your_supabase_project_url
     SUPABASE_ANON_KEY=your_supabase_anon_key
     ```
   - **Important:** Add `.env` to `.gitignore` (already included)

4. **Set up Supabase Database**
   - Create a Supabase project at [supabase.com](https://supabase.com)
   - Run the database setup script:
     ```bash
     # In Supabase SQL Editor, run:
     database/master_setup.sql
   ```
   - See [SETUP_GUIDE.md](SETUP_GUIDE.md) for detailed instructions

5. **Run the app**
   ```bash
   flutter run
   ```

### Hot Reload

Flutter includes hot reload by default! Here's how to use it:

- **VS Code:** Press `Ctrl + F5` (Windows) or `Cmd + F5` (Mac)
- **Terminal:** Press `r` while app is running
- **Hot Restart:** Press `R` (capital) or `Ctrl + Shift + F5`

**Note:** If using `DevicePreview`, you may need to use Hot Restart instead of Hot Reload for some changes.

## 📖 Documentation

- **[Setup Guide](SETUP_GUIDE.md)** - Complete setup instructions
- **[Database Setup](database/master_setup.sql)** - Database schema and RLS policies
- **[RLS Policies Explained](database/RLS_POLICIES_EXPLAINED.md)** - Security policies documentation
- **[Advanced Search Guide](ADVANCED_SEARCH_INTEGRATION_GUIDE.md)** - Search feature documentation
- **[QR Scanner Guide](QR_SCANNER_FEATURE.md)** - QR code scanning setup
- **[Location & Maps Guide](LOCATION_MAP_FEATURE.md)** - Location features documentation

## 🏗️ Project Structure

```
lib/
├── core/                    # Core functionality
│   ├── constants/          # App constants (API keys, config)
│   ├── providers/          # Riverpod providers
│   ├── theme/              # App theme and styling
│   └── utils/              # Utility functions
├── features/               # Feature modules
│   ├── auth/               # Authentication screens
│   ├── home/               # Home screen
│   ├── coupons/            # Coupon-related screens
│   ├── restaurants/        # Restaurant screens
│   ├── restaurant/         # Restaurant owner dashboard
│   │   └── dashboard/      # Dashboard tabs and management
│   ├── search/             # Search functionality
│   ├── map/                # Map view
│   ├── profile/            # User profile
│   ├── notifications/     # Notifications screen
│   └── qr_scanner/        # QR code scanner
├── models/                 # Data models
├── services/              # Backend services and repositories
│   ├── supabase_service.dart
│   ├── coupon_repository.dart
│   ├── restaurant_repository.dart
│   └── ...
├── widgets/               # Reusable widgets
│   ├── coupon_card.dart
│   ├── restaurant_card.dart
│   └── ...
└── main.dart              # App entry point
```

## 🔒 Security Features

- ✅ **Environment Variables** - API keys stored in `.env` file
- ✅ **SQL Injection Protection** - Input sanitization in search queries
- ✅ **Row Level Security (RLS)** - Database-level access control
- ✅ **Secure Storage** - Sensitive data encrypted
- ✅ **Authentication** - Supabase Auth with session management

## ⚡ Performance Optimizations

- ✅ **Debounced Validation** - Reduces validation calls by 90%
- ✅ **RepaintBoundary** - Isolated widget rebuilds
- ✅ **CustomScrollView** - Smoother scrolling performance
- ✅ **Image Caching** - Limited to 200 images (~50-100MB)
- ✅ **Provider Caching** - Prevents redundant API calls
- ✅ **Batch Database Queries** - Eliminates N+1 query problems
- ✅ **Database Indexes** - Optimized query performance

## 🎨 UI/UX Features

### Coupon Creation Form
- **Progress Tracking** - Visual progress bar (0-100%)
- **Real-time Validation** - Green checkmarks for valid fields
- **Smart Error Messages** - Helpful examples instead of generic errors
- **Quick Date Buttons** - 1 Week, 1 Month, 3 Months presets
- **Auto-advance Dates** - Start date selection opens end date picker
- **Live Preview** - Collapsible coupon preview card
- **Relative Dates** - Shows "Today", "Tomorrow" instead of dates
- **Haptic Feedback** - Tactile response on interactions
- **Smooth Animations** - 200ms transitions for all state changes
- **Auto-focus** - Title field automatically focused
- **Reset Button** - One-tap form reset with confirmation

### Search Features
- **Context-aware Search** - Different search modes (coupons/restaurants)
- **Real-time Suggestions** - Search suggestions from history and database
- **Advanced Filters** - Cuisine, price, rating, distance, open now
- **Debounced Queries** - Efficient search performance

## 📱 Supported Platforms

- ✅ **Android** - Fully supported
- ✅ **iOS** - Fully supported
- ✅ **Web** - Supported
- ✅ **Windows** - Supported
- ✅ **macOS** - Supported
- ✅ **Linux** - Supported

## 🗄️ Database

The app uses PostgreSQL via Supabase with:
- **Row Level Security (RLS)** - 34 policies for data access control
- **Foreign Key Constraints** - Data integrity enforcement
- **Indexes** - Optimized query performance
- **Triggers** - Automated data management
- **Functions** - Server-side business logic

See `database/master_setup.sql` for complete schema.

## 🔧 Development

### Running in Debug Mode
```bash
flutter run
```

### Running in Release Mode
```bash
flutter run --release
```

### Building for Production
```bash
# Android
flutter build apk --release

# iOS
flutter build ios --release

# Web
flutter build web --release
```

### Code Quality
- Linting: `flutter analyze`
- Formatting: `dart format .`
- Tests: `flutter test`

## 📊 Development Status

### ✅ Completed Features
- [x] User authentication (Email, Google, Apple)
- [x] Coupon browsing and search
- [x] Restaurant details and profiles
- [x] QR code scanning
- [x] Location-based discovery
- [x] Map view with restaurant locations
- [x] Restaurant owner dashboard
- [x] Coupon creation and management
- [x] Advanced search with filters
- [x] Push notifications
- [x] Save favorite coupons
- [x] Share functionality
- [x] Performance optimizations
- [x] Security enhancements

### 🚧 In Progress
- [ ] Additional analytics features
- [ ] Enhanced notification system
- [ ] Social features

### 📋 Planned
- [ ] Dark mode theme
- [ ] Offline mode
- [ ] Advanced reporting

## 🐛 Troubleshooting

### Hot Reload Not Working
- Use Hot Restart (`R` or `Ctrl + Shift + F5`)
- Check for errors in console
- Try full rebuild: `flutter clean && flutter pub get && flutter run`

### Database Connection Issues
- Verify `.env` file exists and has correct credentials
- Check Supabase project is active
- Ensure database setup script has been run

### Build Errors
- Run `flutter clean`
- Delete `pubspec.lock` and run `flutter pub get`
- Check Flutter version: `flutter --version`

## 📄 License

This project is licensed under the MIT License.

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

### Contribution Guidelines
1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📞 Support

For issues, questions, or suggestions, please open an issue on GitHub.

---

**Built with ❤️ using Flutter**

# Google Places API Setup Guide

## Overview

The restaurant coupon app now uses **Google Places API** for accurate address autocomplete with automatic fallback to Nominatim (free) if the API key is not configured.

## Benefits

- ✅ **Highly accurate** address suggestions for Canadian addresses
- ✅ **Automatic coordinate fetching** - lat/long are automatically captured when selecting an address
- ✅ **Free for testing** - $200 monthly credit covers most usage
- ✅ **Automatic fallback** - Uses free Nominatim if API key is missing
- ✅ **Cost optimized** - Uses session tokens to reduce API costs

## Setup Instructions

### Step 1: Get Google Places API Key

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project (or select existing)
3. Enable the following APIs:
   - **Places API (New)**
   - **Geocoding API**
4. Go to "APIs & Services" > "Credentials"
5. Click "Create Credentials" > "API Key"
6. **Restrict the API key:**
   - Application restrictions: Choose based on your platform (Android/iOS/Web)
   - API restrictions: Select "Restrict key" and choose:
     - Places API
     - Geocoding API
7. Copy your API key

### Step 2: Add API Key to Project

1. Open your `.env` file in the project root
2. Add the following line:
   ```env
   GOOGLE_PLACES_API_KEY=your_api_key_here
   ```
3. Replace `your_api_key_here` with your actual API key
4. **Important:** Make sure `.env` is in `.gitignore` to keep your key secure

### Step 3: Enable Billing (Required)

1. In Google Cloud Console, go to "Billing"
2. Link a billing account (credit card required)
3. **Don't worry!** You get $200 free credit every month
4. Set up billing alerts:
   - Go to "Billing" > "Budgets & alerts"
   - Create alerts at $5, $10, and $50 thresholds

### Step 4: Test

1. Run the app
2. Go to "Create Restaurant" or "Edit Restaurant"
3. Start typing an address
4. You should see accurate suggestions from Google Places
5. When you select a suggestion, coordinates are automatically saved

## Cost Information

### Free Tier
- **First 10,000 Autocomplete requests/month**: FREE
- **First 10,000 Place Details requests/month**: FREE
- **$200 monthly credit**: Automatically applied

### Pricing (After Free Tier)
- **Autocomplete**: $2.83 per 1,000 requests
- **Place Details**: $17.00 per 1,000 requests

### Typical Usage for Restaurant App
- 50 restaurants × 2 edits/month = 100 Place Details = ~$1.70
- 200 autocomplete searches = ~$0.57
- **Total: ~$2.27/month** (well within $200 credit!)

## Features

### Automatic Coordinate Fetching
When a restaurant owner selects an address from autocomplete:
- ✅ Coordinates (lat/long) are automatically captured
- ✅ Saved to database in both `lat`/`lon` and `latitude`/`longitude` fields
- ✅ Restaurant will appear on the map for users

### Coordinate Validation
- ✅ Validates coordinates are within valid ranges (-90 to 90 for lat, -180 to 180 for lon)
- ✅ Shows warning popup if coordinates are missing
- ✅ Allows manual coordinate entry as fallback

### Manual Coordinate Entry
If autocomplete doesn't find the address:
1. Expand "Manual Coordinate Entry" section
2. Enter latitude and longitude manually
3. Coordinates are validated before saving

### Warning System
If coordinates are missing when saving:
- ⚠️ Shows a clear warning dialog
- ⚠️ Explains restaurant won't appear on map
- ⚠️ Provides instructions to fix
- ✅ Still allows saving (restaurant can be updated later)

## Fallback Behavior

If Google Places API key is **not configured**:
- ✅ Automatically uses free Nominatim service
- ✅ No errors or crashes
- ✅ App continues to work normally
- ⚠️ Less accurate results (but still functional)

## Troubleshooting

### "No suggestions appearing"
- Check if API key is in `.env` file
- Verify API key is not restricted incorrectly
- Check Google Cloud Console for API usage/quota
- Try fallback to Nominatim (remove API key temporarily)

### "Coordinates not saving"
- Ensure address was selected from autocomplete suggestions
- Check manual coordinate entry fields
- Verify coordinates are within valid ranges

### "High API costs"
- Review usage in Google Cloud Console
- Check if session tokens are being used (they are automatically)
- Consider restricting API key to specific IPs/apps

## Security Notes

- ⚠️ **Never commit `.env` file to git**
- ⚠️ **Restrict API key** to specific apps/IPs in production
- ⚠️ **Monitor usage** regularly in Google Cloud Console
- ⚠️ **Set billing alerts** to avoid surprises

## Support

For issues or questions:
1. Check Google Cloud Console for API errors
2. Review app logs for geocoding errors
3. Verify `.env` file is loaded correctly
4. Test with Nominatim fallback (remove API key)


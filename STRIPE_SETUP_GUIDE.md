# Stripe Subscription Setup Guide

## Overview
This guide walks you through setting up Stripe products and prices for the restaurant subscription plans.

## Prerequisites
- Stripe account (sign up at https://stripe.com)
- Access to Stripe Dashboard
- Environment variables configured in `.env` file

## Step 1: Create Stripe Products

### 1.1 Basic Plan Product
1. Go to Stripe Dashboard → Products
2. Click "Add product"
3. Configure:
   - **Name**: `Restaurant Coupons - Basic`
   - **Description**: `Basic plan with 4 coupon creations per month`
   - **Pricing**: 
     - **Price**: `$109.00`
     - **Billing period**: `Monthly (recurring)`
   - **Metadata** (optional):
     - `plan_type`: `basic`
     - `coupon_limit`: `4`
     - `recurring_coupons`: `0`
4. Click "Save product"
5. **Copy the Price ID** (starts with `price_`) - you'll need this for `.env`

### 1.2 Premium Plan Product
1. Click "Add product"
2. Configure:
   - **Name**: `Restaurant Coupons - Premium`
   - **Description**: `Premium plan with unlimited coupons, 3 recurring coupons, and featured status`
   - **Pricing**:
     - **Price**: `$159.00`
     - **Billing period**: `Monthly (recurring)`
   - **Metadata** (optional):
     - `plan_type`: `premium`
     - `coupon_limit`: `unlimited`
     - `recurring_coupons`: `3`
     - `featured`: `true`
3. Click "Save product"
4. **Copy the Price ID** - you'll need this for `.env`

### 1.3 Recurring Coupons Add-on Product
1. Click "Add product"
2. Configure:
   - **Name**: `Additional Recurring Coupons`
   - **Description**: `Add 2 additional recurring coupon slots to your plan`
   - **Pricing**:
     - **Price**: `$15.00`
     - **Billing period**: `Monthly (recurring)`
   - **Metadata** (optional):
     - `addon_type`: `recurring_coupons`
     - `quantity`: `2`
3. Click "Save product"
4. **Copy the Price ID** - you'll need this for `.env`

## Step 2: Configure Environment Variables

Add the following to your `.env` file:

```env
# Stripe Configuration
STRIPE_PUBLISHABLE_KEY=pk_test_...  # Get from Stripe Dashboard → Developers → API keys
STRIPE_SECRET_KEY=sk_test_...       # Get from Stripe Dashboard → Developers → API keys
STRIPE_WEBHOOK_SECRET=whsec_...     # Will be created in Step 3

# Stripe Product Price IDs (from Step 1)
STRIPE_BASIC_PLAN_PRICE_ID=price_...
STRIPE_PREMIUM_PLAN_PRICE_ID=price_...
STRIPE_RECURRING_COUPONS_ADDON_PRICE_ID=price_...
```

### Getting Stripe API Keys
1. Go to Stripe Dashboard → Developers → API keys
2. Copy:
   - **Publishable key** (starts with `pk_test_` for test mode, `pk_live_` for live)
   - **Secret key** (starts with `sk_test_` for test mode, `sk_live_` for live)
   - ⚠️ **Keep secret keys secure! Never commit them to version control.**

## Step 3: Set Up Webhook Endpoint

### 3.1 Create Webhook Endpoint in Stripe
1. Go to Stripe Dashboard → Developers → Webhooks
2. Click "Add endpoint"
3. Configure:
   - **Endpoint URL**: `https://your-supabase-project.supabase.co/functions/v1/stripe-webhook`
     - Replace `your-supabase-project` with your actual Supabase project
     - This assumes you'll create a Supabase Edge Function for webhook handling
   - **Description**: `Restaurant Coupons Subscription Webhooks`
   - **Events to send**: Select these events:
     - `customer.subscription.created`
     - `customer.subscription.updated`
     - `customer.subscription.deleted`
     - `invoice.payment_succeeded`
     - `invoice.payment_failed`
4. Click "Add endpoint"
5. **Copy the Signing secret** (starts with `whsec_`) - add to `.env` as `STRIPE_WEBHOOK_SECRET`

### 3.2 Create Supabase Edge Function (Optional but Recommended)
For production, create a Supabase Edge Function to handle webhooks securely:

1. Create file: `supabase/functions/stripe-webhook/index.ts`
2. Implement webhook handler that:
   - Verifies webhook signature
   - Updates subscription records in database
   - Handles subscription lifecycle events
3. Deploy function: `supabase functions deploy stripe-webhook`

**Note**: For development/testing, you can use Stripe CLI to forward webhooks locally:
```bash
stripe listen --forward-to localhost:3000/api/webhooks/stripe
```

## Step 4: Test the Integration

### 4.1 Test Mode
1. Ensure you're using test API keys (`pk_test_` and `sk_test_`)
2. Use Stripe test cards:
   - Success: `4242 4242 4242 4242`
   - Decline: `4000 0000 0000 0002`
   - 3D Secure: `4000 0025 0000 3155`
3. Create a test subscription in the app
4. Verify subscription appears in Stripe Dashboard → Customers
5. Check database `subscriptions` table for new record

### 4.2 Test Webhook Events
1. Use Stripe CLI to trigger test events:
   ```bash
   stripe trigger customer.subscription.created
   stripe trigger invoice.payment_succeeded
   ```
2. Verify database updates correctly

## Step 5: Go Live (Production)

### 5.1 Switch to Live Mode
1. In Stripe Dashboard, toggle to "Live mode"
2. Get live API keys (replace test keys in `.env`)
3. Update webhook endpoint URL to production URL
4. Test with real payment method (small amount recommended)

### 5.2 Security Checklist
- [ ] Secret keys are in `.env` (not committed to git)
- [ ] Webhook signature verification is implemented
- [ ] HTTPS is enabled for webhook endpoint
- [ ] Rate limiting is configured
- [ ] Error logging is set up
- [ ] Subscription status is validated before allowing actions

## Troubleshooting

### Issue: "Stripe price ID not configured"
**Solution**: Ensure all three price IDs are set in `.env` file

### Issue: Webhook not receiving events
**Solution**: 
- Check webhook endpoint URL is correct
- Verify webhook secret matches
- Check Stripe Dashboard → Webhooks → Recent events for errors

### Issue: Subscription not updating in database
**Solution**:
- Check webhook handler logs
- Verify RLS policies allow webhook service role to update subscriptions
- Check database triggers are working

## Support

For Stripe-specific issues:
- Stripe Documentation: https://stripe.com/docs
- Stripe Support: https://support.stripe.com

For app-specific issues:
- Check application logs
- Review database subscription records
- Verify environment variables

## Next Steps

After completing this setup:
1. Run database migration: `database/subscription_schema.sql`
2. Test subscription creation flow
3. Test coupon limit enforcement
4. Test recurring coupon functionality
5. Test featured restaurant prioritization


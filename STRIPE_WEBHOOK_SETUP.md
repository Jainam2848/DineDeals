# Stripe Edge Functions Setup

## Why We Need Stripe Edge Functions

### stripe-operations Function
Handles all Stripe API calls that require the secret key (customer creation, subscriptions, payment intents, etc.). This keeps your secret key secure on the server side instead of exposing it in the mobile app.

### stripe-webhook Function
Receives webhook events from Stripe when subscription events occur (payment succeeded, subscription canceled, etc.). Without webhooks, your database won't automatically update when:
- A subscription payment succeeds
- A subscription is canceled
- A payment fails
- Subscription status changes

## Setup Steps

### 1. Create Both Edge Functions in Supabase

#### 1.1 Initialize Supabase (if not already done)

```bash
# Install Supabase CLI (if not installed)
npm install -g supabase

# Login to Supabase
supabase login

# Link your project (if not already linked)
supabase link --project-ref your-project-ref
```

#### 1.2 Deploy stripe-operations Function

```bash
# Navigate to your project root
cd restaurantcoupon

# Deploy the stripe-operations function
supabase functions deploy stripe-operations
```

#### 1.3 Deploy stripe-webhook Function

```bash
# Deploy the stripe-webhook function
supabase functions deploy stripe-webhook
```

### 2. Add Required Secrets to Supabase

Both functions need environment variables. Add them using Supabase CLI:

```bash
# Add Stripe secret key (needed for stripe-operations)
supabase secrets set STRIPE_SECRET_KEY=sk_test_your_secret_key_here

# Add Stripe webhook secret (needed for stripe-webhook)
# You'll get this in step 3 after creating the webhook endpoint
supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_your_secret_here
```

**Note:** 
- Replace `sk_test_...` with your actual Stripe secret key from Stripe Dashboard → Developers → API keys
- The webhook secret will be added after creating the webhook endpoint in step 3

### 3. Create Webhook Endpoint in Stripe Dashboard

1. Go to [Stripe Dashboard](https://dashboard.stripe.com) → **Developers** → **Webhooks**
2. Click **Add endpoint**
3. Configure:
   - **Endpoint URL**: `https://your-project-id.supabase.co/functions/v1/stripe-webhook`
     - Replace `your-project-id` with your Supabase project ID
   - **Description**: `Restaurant Coupons Subscription Webhooks`
   - **Events to send**: Select these events:
     - `customer.subscription.created`
     - `customer.subscription.updated`
     - `customer.subscription.deleted`
     - `invoice.payment_succeeded`
     - `invoice.payment_failed`
4. Click **Add endpoint**
5. **Copy the Signing secret** (starts with `whsec_`)

### 4. Add Webhook Secret to Supabase

After creating the webhook endpoint in Stripe, add the signing secret:

```bash
supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_your_secret_here
```

Replace `whsec_your_secret_here` with the signing secret you copied from Stripe in step 3.

### 5. Verify Setup

1. In Stripe Dashboard → Webhooks, click on your endpoint
2. Click **Send test webhook** to verify it's working
3. Check Supabase Dashboard → Edge Functions → Logs for webhook events

## Important Notes

- All secrets are stored in Supabase Edge Function secrets (not in `.env` file)
- Both Edge Functions are publicly accessible via Supabase (authentication handled in code)
- Test everything in Stripe test mode before going live
- The `stripe-operations` function requires user authentication (handled automatically)
- The `stripe-webhook` function is called by Stripe (no user authentication needed)

## Function URLs

After deployment, your functions will be available at:
- `stripe-operations`: `https://your-project-id.supabase.co/functions/v1/stripe-operations`
- `stripe-webhook`: `https://your-project-id.supabase.co/functions/v1/stripe-webhook`

Replace `your-project-id` with your actual Supabase project ID.


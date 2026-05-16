# Stripe Webhook Handler

This Edge Function handles Stripe webhook events for subscription management.

## Events Handled

- `customer.subscription.created` - Creates subscription record in database
- `customer.subscription.updated` - Updates subscription status and period
- `customer.subscription.deleted` - Marks subscription as canceled
- `invoice.payment_succeeded` - Updates subscription period after successful payment
- `invoice.payment_failed` - Marks subscription as past_due

## Environment Variables

- `SUPABASE_URL` - Your Supabase project URL (automatically set)
- `SUPABASE_SERVICE_ROLE_KEY` - Service role key for database access (automatically set)
- `STRIPE_WEBHOOK_SECRET` - Webhook signing secret from Stripe Dashboard
- `STRIPE_BASIC_PLAN_PRICE_ID` - **REQUIRED** - Stripe price ID for basic plan (for downgrade detection)
- `STRIPE_PREMIUM_PLAN_PRICE_ID` - **REQUIRED** - Stripe price ID for premium plan (for downgrade detection)

## Setup

1. Deploy the function:
   ```bash
   supabase functions deploy stripe-webhook
   ```

2. Get the function URL from Supabase Dashboard

3. Configure webhook in Stripe Dashboard:
   - Go to Developers > Webhooks
   - Add endpoint: `https://your-project.supabase.co/functions/v1/stripe-webhook`
   - Select events:
     - `customer.subscription.created`
     - `customer.subscription.updated`
     - `customer.subscription.deleted`
     - `invoice.payment_succeeded`
     - `invoice.payment_failed`
   - Copy the webhook signing secret
   - Add to Supabase secrets: `supabase secrets set STRIPE_WEBHOOK_SECRET=whsec_...`

4. **Add price ID environment variables (REQUIRED for downgrade detection)**:
   
   **Option A: Via Supabase Dashboard (Recommended)**
   1. Go to Project Settings → Edge Functions
   2. Click on "stripe-webhook" function
   3. Go to "Settings" tab
   4. Scroll to "Environment Variables"
   5. Add:
      - `STRIPE_BASIC_PLAN_PRICE_ID` = your basic plan price ID
      - `STRIPE_PREMIUM_PLAN_PRICE_ID` = your premium plan price ID
   6. Click "Save" and redeploy the function
   
   **Option B: Via Supabase CLI**
   ```bash
   supabase secrets set STRIPE_BASIC_PLAN_PRICE_ID=price_xxxxx
   supabase secrets set STRIPE_PREMIUM_PLAN_PRICE_ID=price_xxxxx
   ```
   
   **Why these are needed**: The webhook uses price IDs to determine plan_type when subscription schedules complete, ensuring downgrades are detected correctly.

## Security Note

In production, you should verify the webhook signature using the Stripe SDK. The current implementation trusts the webhook for simplicity, but this should be updated for production use.


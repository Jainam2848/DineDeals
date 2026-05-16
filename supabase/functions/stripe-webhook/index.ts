// Note: TypeScript errors in IDE are expected - this code runs on Deno at runtime in Supabase Edge Functions
// Install Deno extension in VS Code to resolve: https://marketplace.visualstudio.com/items?itemName=denoland.vscode-deno
// @ts-ignore - Deno HTTP server import (works at runtime)
import { serve } from 'https://deno.land/std@0.192.0/http/server.ts';
// @ts-ignore - Supabase client import (works at runtime)
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

interface StripeEvent {
  id: string;
  type: string;
  data: {
    object: any;
  };
}

interface WebhookLog {
  event_id: string;
  event_type: string;
  status: 'success' | 'failed' | 'retrying';
  error_message?: string;
  retry_count: number;
  created_at: string;
  processed_at?: string;
}

// Fix #18: Retry configuration
const MAX_RETRIES = 3;
const INITIAL_RETRY_DELAY_MS = 1000; // 1 second
const MAX_RETRY_DELAY_MS = 30000; // 30 seconds

// Fix #18: Exponential backoff delay calculation
function calculateRetryDelay(retryCount: number): number {
  const delay = Math.min(
    INITIAL_RETRY_DELAY_MS * Math.pow(2, retryCount),
    MAX_RETRY_DELAY_MS
  );
  // Add jitter to prevent thundering herd
  return delay + Math.random() * 1000;
}

// Fix #18: Log webhook event for monitoring
async function logWebhookEvent(
  supabase: any,
  event: StripeEvent,
  status: 'success' | 'failed' | 'retrying',
  errorMessage?: string,
  retryCount: number = 0
): Promise<void> {
  try {
    const log: WebhookLog = {
      event_id: event.id,
      event_type: event.type,
      status,
      error_message: errorMessage,
      retry_count: retryCount,
      created_at: new Date().toISOString(),
      processed_at: status === 'success' ? new Date().toISOString() : undefined,
    };

    // Use INSERT ... ON CONFLICT to update existing records
    // This handles retries of the same event_id gracefully
    const { error } = await supabase
      .from('webhook_logs')
      .upsert(
        {
          ...log,
          // Preserve original created_at on update
          created_at: undefined, // Let database handle this on insert
        },
        {
          onConflict: 'event_id',
          ignoreDuplicates: false,
        }
      )
      .select()
      .single();

    if (error) {
      // If upsert fails, try update
      const { error: updateError } = await supabase
        .from('webhook_logs')
        .update({
          status,
          error_message: errorMessage,
          retry_count: retryCount,
          processed_at: status === 'success' ? new Date().toISOString() : undefined,
        })
        .eq('event_id', event.id);

      if (updateError) {
        // Table might not exist or other error, log to console instead
        console.error('Failed to log webhook event:', updateError);
        console.log('Webhook log:', JSON.stringify(log));
      }
    }
  } catch (e) {
    console.error('Error logging webhook event:', e);
  }
}

// Fix #18: Retry handler with exponential backoff
async function retryWithBackoff<T>(
  fn: () => Promise<T>,
  retryCount: number = 0,
  event: StripeEvent,
  supabase: any
): Promise<T> {
  try {
    return await fn();
  } catch (error) {
    if (retryCount >= MAX_RETRIES) {
      // Log final failure
      await logWebhookEvent(
        supabase,
        event,
        'failed',
        error.message || String(error),
        retryCount
      );
      throw error;
    }

    // Log retry attempt
    await logWebhookEvent(
      supabase,
      event,
      'retrying',
      error.message || String(error),
      retryCount + 1
    );

    // Calculate delay with exponential backoff
    const delay = calculateRetryDelay(retryCount);
    console.log(
      `Retrying webhook event ${event.id} (attempt ${retryCount + 1}/${MAX_RETRIES}) after ${delay}ms`
    );

    // Wait before retrying
    await new Promise((resolve) => setTimeout(resolve, delay));

    // Retry
    return retryWithBackoff(fn, retryCount + 1, event, supabase);
  }
}

serve(async (req) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  const startTime = Date.now();
  let event: StripeEvent | null = null;

  try {
    // Get Supabase client
    // @ts-ignore - Deno.env is available at runtime
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    // @ts-ignore - Deno.env is available at runtime
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Get Stripe webhook secret
    // @ts-ignore - Deno.env is available at runtime
    const stripeWebhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET');
    if (!stripeWebhookSecret) {
      throw new Error('STRIPE_WEBHOOK_SECRET not configured');
    }

    // Get the raw body and signature
    const body = await req.text();
    const signature = req.headers.get('stripe-signature');
    
    if (!signature) {
      throw new Error('Missing stripe-signature header');
    }

    // Fix #18: Verify webhook signature (in production, use Stripe SDK)
    // For now, we'll parse the event (in production, verify signature)
    event = JSON.parse(body) as StripeEvent;

    console.log(`Received Stripe event: ${event.type} (${event.id})`);

    // Fix #18: Process event with retry logic
    await retryWithBackoff(
      async () => {
    // Handle different event types
        switch (event!.type) {
      case 'customer.subscription.created':
            await handleSubscriptionCreated(supabase, event!.data.object);
        break;

      case 'customer.subscription.updated':
            await handleSubscriptionUpdated(supabase, event!.data.object);
        break;

      case 'customer.subscription.deleted':
            await handleSubscriptionDeleted(supabase, event!.data.object);
        break;

      case 'invoice.payment_succeeded':
            await handlePaymentSucceeded(supabase, event!.data.object);
        break;

      case 'invoice.payment_failed':
            await handlePaymentFailed(supabase, event!.data.object);
        break;

      case 'subscription_schedule.released':
            await handleSubscriptionScheduleReleased(supabase, event!.data.object);
        break;

      case 'subscription_schedule.completed':
            await handleSubscriptionScheduleCompleted(supabase, event!.data.object);
        break;

      default:
            console.log(`Unhandled event type: ${event!.type}`);
    }
      },
      0,
      event,
      supabase
    );

    // Log success
    if (event) {
      await logWebhookEvent(supabase, event, 'success');
    }

    const processingTime = Date.now() - startTime;
    console.log(`Webhook processed successfully in ${processingTime}ms`);

    return new Response(
      JSON.stringify({ received: true, processing_time_ms: processingTime }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200,
      },
    );
  } catch (error) {
    const processingTime = Date.now() - startTime;
    console.error(`Webhook error after ${processingTime}ms:`, error);

    // Log failure
    if (event) {
      await logWebhookEvent(
        createClient(
          // @ts-ignore - Deno.env is available at runtime
          Deno.env.get('SUPABASE_URL')!,
          // @ts-ignore - Deno.env is available at runtime
          Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
        ),
        event,
        'failed',
        error.message || String(error),
        MAX_RETRIES
      );
    }

    // Return 500 to trigger Stripe retry (Stripe will retry failed webhooks)
    return new Response(
      JSON.stringify({
        error: error.message || 'Internal server error',
        processing_time_ms: processingTime,
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 500, // Return 500 to trigger Stripe's automatic retry
      },
    );
  }
});

async function handleSubscriptionCreated(supabase: any, subscription: any) {
  console.log('Handling subscription.created:', subscription.id);

  const restaurantId = subscription.metadata?.restaurant_id;
  if (!restaurantId) {
    throw new Error('Missing restaurant_id in subscription metadata');
  }

  // Check if subscription already exists
  const { data: existing } = await supabase
    .from('subscriptions')
    .select('id')
    .eq('stripe_subscription_id', subscription.id)
    .maybeSingle();

  if (existing) {
    console.log('Subscription already exists, updating instead');
    await handleSubscriptionUpdated(supabase, subscription);
    return;
  }

  // Create subscription record
  const { error } = await supabase.from('subscriptions').insert({
    restaurant_id: restaurantId,
    stripe_subscription_id: subscription.id,
    stripe_customer_id: subscription.customer,
    plan_type: subscription.metadata?.plan_type || 'basic',
    status: subscription.status,
    current_period_start: new Date(subscription.current_period_start * 1000).toISOString(),
    current_period_end: new Date(subscription.current_period_end * 1000).toISOString(),
    cancel_at_period_end: subscription.cancel_at_period_end || false,
  });

  if (error) {
    console.error('Error creating subscription:', error);
    throw error;
  }

  console.log('Subscription created successfully');
}

async function handleSubscriptionUpdated(supabase: any, subscription: any) {
  console.log('Handling subscription.updated:', subscription.id);

  // Get price IDs from environment variables to map to plan types
  // @ts-ignore - Deno.env is available at runtime
  const basicPlanPriceId = Deno.env.get('STRIPE_BASIC_PLAN_PRICE_ID');
  // @ts-ignore - Deno.env is available at runtime
  const premiumPlanPriceId = Deno.env.get('STRIPE_PREMIUM_PLAN_PRICE_ID');

  // Warn if price IDs are not configured (but don't fail - will use fallback methods)
  if (!basicPlanPriceId || !premiumPlanPriceId) {
    console.warn('⚠️ STRIPE_BASIC_PLAN_PRICE_ID or STRIPE_PREMIUM_PLAN_PRICE_ID not configured');
    console.warn('   Price ID mapping will not work. Please configure environment variables.');
  }

  // Determine plan_type from subscription metadata or items
  let planType = subscription.metadata?.plan_type;
  let planTypeSource = 'metadata';
  
  // If plan_type not in metadata, try to determine from subscription items
  // This handles cases where subscription schedule changed the plan at period end
  if (!planType && subscription.items?.data && subscription.items.data.length > 0) {
    const priceId = subscription.items.data[0].price?.id;
    if (priceId) {
      // Map price ID to plan type using environment variables
      if (basicPlanPriceId && priceId === basicPlanPriceId) {
        planType = 'basic';
        planTypeSource = 'price_id_mapping';
        console.log('✅ Mapped price ID to basic plan:', priceId);
      } else if (premiumPlanPriceId && priceId === premiumPlanPriceId) {
        planType = 'premium';
        planTypeSource = 'price_id_mapping';
        console.log('✅ Mapped price ID to premium plan:', priceId);
      } else {
        // Fallback to metadata if price ID doesn't match known IDs
        planType = subscription.metadata?.pending_plan_type || subscription.metadata?.plan_type;
        planTypeSource = 'metadata_fallback';
        console.log('⚠️ Price ID not recognized, using metadata:', { priceId, planType });
      }
    }
  }

  // If still no plan_type, try to get it from existing subscription in database
  // BUT only as a last resort - we should have determined it by now
  if (!planType) {
    const { data: existingSub } = await supabase
      .from('subscriptions')
      .select('plan_type')
      .eq('stripe_subscription_id', subscription.id)
      .maybeSingle();
    
    if (existingSub) {
      planType = existingSub.plan_type;
      planTypeSource = 'database_fallback';
      console.log('⚠️ Using existing plan_type from database (fallback):', planType);
    } else {
      console.error('❌ Could not determine plan_type for subscription:', subscription.id);
      throw new Error('Could not determine plan_type for subscription');
    }
  }

  const updateData: any = {
    status: subscription.status,
    current_period_start: new Date(subscription.current_period_start * 1000).toISOString(),
    current_period_end: new Date(subscription.current_period_end * 1000).toISOString(),
    cancel_at_period_end: subscription.cancel_at_period_end || false,
    canceled_at: subscription.canceled_at
      ? new Date(subscription.canceled_at * 1000).toISOString()
      : null,
    updated_at: new Date().toISOString(),
  };

  // Get current subscription to check if plan_type is changing and to compare period
  const { data: currentSub, error: fetchError } = await supabase
    .from('subscriptions')
    .select('plan_type, restaurant_id, current_period_start, id')
    .eq('stripe_subscription_id', subscription.id)
    .maybeSingle();

  if (fetchError) {
    console.error('❌ Error fetching subscription from database:', fetchError);
    throw new Error(`Database error: ${fetchError.message}`);
  }

  if (!currentSub) {
    console.error('❌ Subscription not found in database:', subscription.id);
    throw new Error('Subscription not found in database');
  }

  // Store old period start before updating (to detect new billing cycle)
  const oldPeriodStart = currentSub.current_period_start 
    ? Math.floor(new Date(currentSub.current_period_start).getTime() / 1000)
    : null;

  // Always update plan_type if we determined it (don't skip if same - ensures sync)
  if (planType) {
    const planTypeChanged = currentSub.plan_type !== planType;
    updateData.plan_type = planType;
    
    if (planTypeChanged) {
      console.log(`🔄 Plan type changed: ${currentSub.plan_type} → ${planType} (source: ${planTypeSource})`);
    } else {
      console.log(`✅ Plan type confirmed: ${planType} (source: ${planTypeSource})`);
    }
  } else {
    console.error('❌ No plan_type determined, keeping existing value');
    // Don't throw - allow other updates to proceed
  }

  const { error } = await supabase
    .from('subscriptions')
    .update(updateData)
    .eq('stripe_subscription_id', subscription.id);

  if (error) {
    console.error('❌ Error updating subscription:', error);
    throw error;
  }

  console.log('✅ Subscription updated successfully');

  // Handle subscription items changes (for addons)
  if (subscription.items?.data) {
    const items = subscription.items.data;
    const currentPeriodStart = subscription.current_period_start;
    
    // Get current addons from database
    const { data: currentAddons, error: addonsError } = await supabase
      .from('subscription_addons')
      .select('*')
      .eq('subscription_id', currentSub.id);

    if (addonsError) {
      console.warn('⚠️ Could not fetch current addons:', addonsError);
    } else if (currentAddons) {
      // Check for addons that should be removed at period end
      // When subscription period changes (new period_start), remove addons marked for cancellation
      for (const addon of currentAddons) {
        const itemExists = items.some(
          (item: any) => item.id === addon.stripe_subscription_item_id
        );
        
        // If addon is marked for cancellation and item still exists in Stripe,
        // check if we're in a new billing period (period start changed)
        if (addon.cancel_at_period_end) {
          // If period has changed (new billing cycle started), remove the addon
          // OR if item no longer exists in Stripe (was already removed)
          const periodChanged = oldPeriodStart && currentPeriodStart > oldPeriodStart;
          if (!itemExists || periodChanged) {
            // Delete from Stripe if it still exists
            if (itemExists) {
              // @ts-ignore
              const stripeSecretKey = Deno.env.get('STRIPE_SECRET_KEY');
              if (stripeSecretKey) {
                try {
                  const deleteResponse = await fetch(
                    `https://api.stripe.com/v1/subscription_items/${addon.stripe_subscription_item_id}`,
                    {
                      method: 'DELETE',
                      headers: {
                        'Authorization': `Bearer ${stripeSecretKey}`,
                      },
                    }
                  );
                  
                  if (!deleteResponse.ok) {
                    const error = await deleteResponse.json();
                    console.error(`❌ Failed to delete addon item from Stripe:`, error);
                  } else {
                    console.log(`✅ Deleted addon item from Stripe: ${addon.stripe_subscription_item_id}`);
                  }
                } catch (e) {
                  console.error(`❌ Error deleting addon from Stripe:`, e);
                }
              }
            }
            
            // Delete from database
            const { error: deleteError } = await supabase
              .from('subscription_addons')
              .delete()
              .eq('id', addon.id);
            
            if (deleteError) {
              console.error(`❌ Failed to remove addon ${addon.id} from database:`, deleteError);
            } else {
              console.log(`✅ Removed addon ${addon.id} - canceled at period end`);
            }
          }
        } else if (!itemExists) {
          // Item was removed from Stripe but not marked for cancellation - clean up database
          const { error: deleteError } = await supabase
            .from('subscription_addons')
            .delete()
            .eq('id', addon.id);
          
          if (deleteError) {
            console.error(`❌ Failed to remove orphaned addon ${addon.id}:`, deleteError);
          } else {
            console.log(`✅ Removed orphaned addon ${addon.id} - item no longer exists in Stripe`);
          }
        }
      }

      // Check for new items (addons that were added)
      // @ts-ignore - Deno.env is available at runtime
      const addonPriceId = Deno.env.get('STRIPE_RECURRING_COUPONS_ADDON_PRICE_ID');
      
      for (const item of items) {
        const priceId = item.price?.id;
        if (priceId && priceId !== basicPlanPriceId && priceId !== premiumPlanPriceId) {
          // This might be an addon
          const addonExists = currentAddons.some(
            (addon: any) => addon.stripe_subscription_item_id === item.id
          );
          
          if (!addonExists) {
            // New addon - check if it's the recurring coupons addon
            if (addonPriceId && priceId === addonPriceId) {
              const { error: insertError } = await supabase
                .from('subscription_addons')
                .insert({
                  subscription_id: currentSub.id,
                  addon_type: 'recurring_coupons',
                  quantity: item.quantity || 2,
                  stripe_subscription_item_id: item.id,
                  cancel_at_period_end: false,
                });
              
              if (insertError) {
                console.error(`❌ Failed to add new addon:`, insertError);
              } else {
                console.log(`✅ Added new recurring coupons addon: ${item.id}`);
              }
            } else {
              console.log(`⚠️ Unknown addon price ID: ${priceId} (not configured or not recurring coupons addon)`);
            }
          }
        }
      }
    }
  }
}

async function handleSubscriptionDeleted(supabase: any, subscription: any) {
  console.log('Handling subscription.deleted:', subscription.id);

  const { error } = await supabase
    .from('subscriptions')
    .update({
      status: 'canceled',
      canceled_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    })
    .eq('stripe_subscription_id', subscription.id);

  if (error) {
    console.error('Error deleting subscription:', error);
    throw error;
  }

  console.log('Subscription marked as canceled');
}

async function handlePaymentSucceeded(supabase: any, invoice: any) {
  console.log('Handling invoice.payment_succeeded:', invoice.id);

  if (!invoice.subscription) {
    console.log('Invoice is not for a subscription, skipping');
    return;
  }

  // Update subscription period
  const subscription = invoice.subscription;
  const { error } = await supabase
    .from('subscriptions')
    .update({
      current_period_start: new Date(subscription.current_period_start * 1000).toISOString(),
      current_period_end: new Date(subscription.current_period_end * 1000).toISOString(),
      status: subscription.status,
      updated_at: new Date().toISOString(),
    })
    .eq('stripe_subscription_id', subscription);

  if (error) {
    console.error('Error updating subscription on payment:', error);
    throw error;
  }

  console.log('Subscription period updated after payment');
}

async function handlePaymentFailed(supabase: any, invoice: any) {
  console.log('Handling invoice.payment_failed:', invoice.id);

  if (!invoice.subscription) {
    console.log('Invoice is not for a subscription, skipping');
    return;
  }

  // Mark subscription as past_due
  const subscription = invoice.subscription;
  const { error } = await supabase
    .from('subscriptions')
    .update({
      status: 'past_due',
      updated_at: new Date().toISOString(),
    })
    .eq('stripe_subscription_id', subscription);

  if (error) {
    console.error('Error updating subscription on payment failure:', error);
    throw error;
  }

  console.log('Subscription marked as past_due');
}

// Handle subscription schedule released event
// This fires when a subscription schedule is released and the subscription is updated
async function handleSubscriptionScheduleReleased(supabase: any, schedule: any) {
  console.log('Handling subscription_schedule.released:', schedule.id);
  
  const subscriptionId = schedule.subscription;
  if (!subscriptionId) {
    console.log('Schedule has no subscription, skipping');
    return;
  }

  // Fetch the updated subscription from Stripe to get the new plan
  // The subscription.updated event should also fire, but we handle this as a backup
  console.log('Schedule released for subscription:', subscriptionId);
  console.log('Note: subscription.updated event should also fire with updated plan');
}

// Handle subscription schedule completed event
// This fires when a subscription schedule completes successfully
async function handleSubscriptionScheduleCompleted(supabase: any, schedule: any) {
  console.log('Handling subscription_schedule.completed:', schedule.id);
  
  const subscriptionId = schedule.subscription;
  if (!subscriptionId) {
    console.log('Schedule has no subscription, skipping');
    return;
  }

  // When a schedule completes, the subscription should have been updated
  // The subscription.updated event should have already fired
  // But we can verify the subscription was updated correctly
  console.log('Schedule completed for subscription:', subscriptionId);
  
  // Verify subscription was updated correctly
  const { data: subscription } = await supabase
    .from('subscriptions')
    .select('plan_type, status')
    .eq('stripe_subscription_id', subscriptionId)
    .maybeSingle();

  if (subscription) {
    console.log('✅ Subscription after schedule completion:', {
      plan_type: subscription.plan_type,
      status: subscription.status,
    });
  } else {
    console.error('❌ Subscription not found after schedule completion:', subscriptionId);
  }
}

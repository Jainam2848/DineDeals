// Supabase Edge Function for Stripe operations requiring secret key
// This keeps the secret key secure on the server side
// @ts-ignore - Deno HTTP server import
import { serve } from 'https://deno.land/std@0.192.0/http/server.ts';
// @ts-ignore - Supabase client import
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

interface StripeRequest {
  action: 'create_customer' | 'create_ephemeral_key' | 'create_subscription' | 
          'get_subscription' | 'update_subscription' | 'create_setup_intent' | 
          'get_invoice' | 'finalize_invoice' | 'create_payment_intent_for_invoice' | 
          'get_payment_intent' | 'schedule_subscription_change' |
          'add_subscription_item' | 'remove_subscription_item' | 'pay_invoice';
  data: any;
}

serve(async (req) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    // Verify user is authenticated
    const authHeader = req.headers.get('authorization');
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: 'Unauthorized' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    // Get Supabase client
    // @ts-ignore
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!;
    // @ts-ignore
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    // Verify user token
    const token = authHeader.replace('Bearer ', '');
    const { data: { user }, error: authError } = await supabase.auth.getUser(token);
    
    if (authError || !user) {
      return new Response(
        JSON.stringify({ error: 'Invalid authentication token' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    // Get Stripe secret key
    // @ts-ignore
    const stripeSecretKey = Deno.env.get('STRIPE_SECRET_KEY');
    if (!stripeSecretKey) {
      throw new Error('STRIPE_SECRET_KEY not configured');
    }

    const request: StripeRequest = await req.json();
    const { action, data } = request;

    let result: any;

    // Route to appropriate Stripe operation
    switch (action) {
      case 'create_customer':
        result = await createStripeCustomer(stripeSecretKey, data);
        break;

      case 'create_ephemeral_key':
        result = await createEphemeralKey(stripeSecretKey, data);
        break;

      case 'create_subscription':
        result = await createStripeSubscription(stripeSecretKey, data);
        break;

      case 'get_subscription':
        result = await getStripeSubscription(stripeSecretKey, data.subscriptionId);
        break;

      case 'update_subscription':
        result = await updateStripeSubscription(stripeSecretKey, data);
        break;

      case 'create_setup_intent':
        result = await createSetupIntent(stripeSecretKey, data);
        break;

      case 'get_invoice':
        result = await getStripeInvoice(stripeSecretKey, data.invoiceId);
        break;

      case 'finalize_invoice':
        result = await finalizeStripeInvoice(stripeSecretKey, data.invoiceId);
        break;

      case 'create_payment_intent_for_invoice':
        result = await createPaymentIntentForInvoice(stripeSecretKey, data);
        break;

      case 'get_payment_intent':
        result = await getStripePaymentIntent(stripeSecretKey, data.paymentIntentId);
        break;

      case 'schedule_subscription_change':
        result = await scheduleSubscriptionChange(stripeSecretKey, data);
        break;

      case 'add_subscription_item':
        result = await addSubscriptionItem(stripeSecretKey, data);
        break;

      case 'remove_subscription_item':
        result = await removeSubscriptionItem(stripeSecretKey, data);
        break;

      case 'pay_invoice':
        result = await payStripeInvoice(stripeSecretKey, data);
        break;

      default:
        return new Response(
          JSON.stringify({ error: 'Invalid action' }),
          { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        );
    }

    return new Response(
      JSON.stringify(result),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    );
  } catch (error) {
    console.error('Stripe operation error:', error);
    return new Response(
      JSON.stringify({ 
        error: error.message || 'Internal server error',
        details: error.toString()
      }),
      { 
        status: 500, 
        headers: { ...corsHeaders, 'Content-Type': 'application/json' } 
      }
    );
  }
});

// Create Stripe customer
async function createStripeCustomer(secretKey: string, data: any) {
  const formData = new URLSearchParams();
  formData.append('email', data.email);
  if (data.name) formData.append('name', data.name);
  if (data.phone) formData.append('phone', data.phone);
  if (data.metadata) {
    Object.entries(data.metadata).forEach(([key, value]) => {
      formData.append(`metadata[${key}]`, String(value));
    });
  }

  const response = await fetch('https://api.stripe.com/v1/customers', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to create customer');
  }

  return await response.json();
}

// Create ephemeral key
async function createEphemeralKey(secretKey: string, data: any) {
  const formData = new URLSearchParams();
  formData.append('customer', data.customerId);

  // Stripe-Version header is REQUIRED for ephemeral keys
  // Use the version passed from the client (Flutter Stripe SDK version)
  // or fallback to a recent stable version
  const stripeVersion = data.stripeVersion || '2024-11-20.acacia';

  const response = await fetch('https://api.stripe.com/v1/ephemeral_keys', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
      'Stripe-Version': stripeVersion,
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    console.error('Failed to create ephemeral key:', error);
    throw new Error(error.error?.message || 'Failed to create ephemeral key');
  }

  return await response.json();
}

// Create Stripe subscription
async function createStripeSubscription(secretKey: string, data: any) {
  const formData = new URLSearchParams();
  formData.append('customer', data.customerId);
  formData.append('items[0][price]', data.priceId);
  formData.append('payment_behavior', 'default_incomplete');
  formData.append('payment_settings[payment_method_types][]', 'card');
  // Expand both latest_invoice and payment_intent within it
  formData.append('expand[]', 'latest_invoice');
  formData.append('expand[]', 'latest_invoice.payment_intent');
  
  if (data.metadata) {
    Object.entries(data.metadata).forEach(([key, value]) => {
      formData.append(`metadata[${key}]`, String(value));
    });
  }

  const response = await fetch('https://api.stripe.com/v1/subscriptions', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to create subscription');
  }

  const subscription = await response.json();
  
  // Always check and finalize invoice if payment_intent is missing
  // This ensures the payment intent is created for the payment sheet
  // With payment_behavior: 'default_incomplete', finalizing won't charge immediately
  if (subscription.latest_invoice) {
    const invoice = subscription.latest_invoice;
    const invoiceId = invoice.id;
    const invoiceStatus = invoice.status;
    const hasPaymentIntent = invoice.payment_intent !== null && 
                             invoice.payment_intent !== undefined &&
                             typeof invoice.payment_intent === 'object';
    
    // If payment_intent is missing or not expanded, try to finalize the invoice
    // Only finalize if invoice is in draft status (not already finalized)
    // An invoice can be "open" but already finalized, so we only finalize drafts
    if (!hasPaymentIntent && invoiceStatus === 'draft') {
      try {
        console.log(`Finalizing draft invoice ${invoiceId} (status: ${invoiceStatus})`);
        
        // Finalize the invoice to create the payment intent
        // With payment_behavior: 'default_incomplete', this won't charge immediately
        // The payment intent will be in 'requires_payment_method' state
        const finalizeResponse = await fetch(
          `https://api.stripe.com/v1/invoices/${invoiceId}/finalize?expand[]=payment_intent`,
          {
            method: 'POST',
            headers: {
              'Authorization': `Bearer ${secretKey}`,
            },
          }
        );
        
        if (finalizeResponse.ok) {
          const finalizedInvoice = await finalizeResponse.json();
          // Update the subscription's latest_invoice with the finalized one
          subscription.latest_invoice = finalizedInvoice;
          console.log('✅ Invoice finalized successfully');
          console.log('Payment intent ID:', finalizedInvoice.payment_intent?.id);
          console.log('Payment intent status:', finalizedInvoice.payment_intent?.status);
        } else {
          const error = await finalizeResponse.json();
          // Check if error is "already finalized" - this is expected and not an error
          const errorMessage = error.error?.message || '';
          if (errorMessage.toLowerCase().includes('already finalized') || 
              errorMessage.toLowerCase().includes('re-finalize')) {
            console.log('ℹ️ Invoice is already finalized (expected), skipping finalization');
          } else {
            console.error('❌ Failed to finalize invoice:', JSON.stringify(error, null, 2));
          }
        }
      } catch (finalizeError) {
        console.error('❌ Error finalizing invoice:', finalizeError);
        // Continue anyway - the fallback in Dart code will handle it
      }
    } else if (hasPaymentIntent) {
      console.log('✅ Invoice already has payment intent:', invoice.payment_intent?.id);
    } else if (invoiceStatus === 'open' || invoiceStatus === 'paid') {
      // Invoice is already finalized (open/paid) but has no payment_intent
      // This can happen with subscriptions - the Dart code will create PaymentIntent manually
      console.log(`ℹ️ Invoice ${invoiceId} is finalized (${invoiceStatus}) but has no payment_intent. Dart code will create PaymentIntent manually.`);
    } else {
      console.log(`⚠️ Invoice ${invoiceId} status is ${invoiceStatus}, skipping finalization`);
    }
  }
  
  return subscription;
}

// Get Stripe subscription
async function getStripeSubscription(secretKey: string, subscriptionId: string) {
  const response = await fetch(
    `https://api.stripe.com/v1/subscriptions/${subscriptionId}?expand[]=latest_invoice.payment_intent`,
    {
      method: 'GET',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
      },
    }
  );

  if (!response.ok) {
    const error = await response.json();
    const errorMessage = error.error?.message || 'Failed to get subscription';
    const errorCode = error.error?.code;
    
    // Check if subscription doesn't exist (was deleted)
    if (response.status === 404 || 
        errorCode === 'resource_missing' ||
        errorMessage.toLowerCase().includes('no such subscription')) {
      throw new Error(`No such subscription: Subscription ${subscriptionId} does not exist in Stripe (may have been deleted)`);
    }
    
    throw new Error(errorMessage);
  }

  return await response.json();
}

// Update Stripe subscription
async function updateStripeSubscription(secretKey: string, data: any) {
  console.log('🚀 [UPDATE_SUBSCRIPTION] Starting updateStripeSubscription function');
  console.log('🚀 [UPDATE_SUBSCRIPTION] Input data:', JSON.stringify({
    subscriptionId: data.subscriptionId,
    newPriceId: data.newPriceId,
    itemId: data.itemId,
    isDowngrade: data.isDowngrade,
    scheduleAtPeriodEnd: data.scheduleAtPeriodEnd,
    prorationBehavior: data.prorationBehavior,
    hasMetadata: !!data.metadata,
  }));
  
  // Validate required parameters
  if (!data.subscriptionId) {
    throw new Error('subscriptionId is required');
  }

  // CRITICAL: Check subscription status FIRST before attempting any updates
  // Stripe does not allow updating subscriptions that are 'incomplete_expired'
  let subscription;
  try {
    console.log(`🔍 [UPDATE_SUBSCRIPTION] Fetching subscription ${data.subscriptionId}...`);
    subscription = await getStripeSubscription(secretKey, data.subscriptionId);
    console.log(`🔍 [UPDATE_SUBSCRIPTION] Subscription fetched successfully`);
    console.log(`   Status: ${subscription.status}`);
    console.log(`   Customer: ${subscription.customer}`);
    console.log(`   Has latest_invoice: ${!!subscription.latest_invoice}`);
  } catch (error: any) {
    // Check if subscription was deleted from Stripe
    const errorMessage = error.message || error.toString();
    if (errorMessage.includes('No such subscription') || 
        errorMessage.includes('does not exist in Stripe')) {
      console.error('❌ Subscription does not exist in Stripe:', data.subscriptionId);
      throw new Error(`Subscription ${data.subscriptionId} does not exist in Stripe (may have been deleted). Please create a new subscription.`);
    }
    console.error('❌ Failed to get subscription status:', error);
    throw new Error(`Failed to get subscription: ${error.message}`);
  }

  const subscriptionStatus = subscription.status;
  console.log(`📊 Subscription status: ${subscriptionStatus}`);

  // Block updates for incomplete_expired subscriptions
  // These subscriptions cannot be updated - user must complete payment first
  if (subscriptionStatus === 'incomplete_expired') {
    throw new Error('You cannot update a subscription that is \'incomplete_expired\'. Please complete your payment setup first by updating your payment method.');
  }

  // Also block updates for incomplete subscriptions (unless it's a specific case we handle)
  // For downgrades, we might allow it, but Stripe still won't allow the update
  if (subscriptionStatus === 'incomplete' && data.newPriceId) {
    throw new Error('You cannot update a subscription that is \'incomplete\'. Please complete your payment setup first by updating your payment method.');
  }

  // CRITICAL: For upgrades, ensure customer has a default payment method
  // If not, try to get it from the subscription's latest invoice and attach it
  // Note: Since we're now scheduling changes for next billing cycle, payment method
  // is less critical, but we still try to attach it for future use
  const isUpgrade = data.isDowngrade !== true && data.newPriceId;
  const isDowngrade = data.isDowngrade === true;
  console.log('🔍 [PAYMENT_METHOD_CHECK] Starting payment method check for upgrade');
  console.log(`   isUpgrade: ${isUpgrade}`);
  console.log(`   isDowngrade: ${isDowngrade}`);
  console.log(`   newPriceId: ${data.newPriceId}`);
  
  if (isUpgrade) {
    const customerId = subscription.customer;
    console.log(`🔍 [PAYMENT_METHOD_CHECK] Customer ID: ${customerId}`);
    console.log(`🔍 [PAYMENT_METHOD_CHECK] Subscription customer field type: ${typeof subscription.customer}`);
    
    if (customerId) {
      try {
        console.log(`🔍 [PAYMENT_METHOD_CHECK] Fetching customer details from Stripe...`);
        // Check if customer has a default payment method
        const customerResponse = await fetch(
          `https://api.stripe.com/v1/customers/${customerId}`,
          {
            method: 'GET',
            headers: {
              'Authorization': `Bearer ${secretKey}`,
            },
          }
        );
        
        console.log(`🔍 [PAYMENT_METHOD_CHECK] Customer fetch response status: ${customerResponse.status}`);
        
        if (customerResponse.ok) {
          const customer = await customerResponse.json();
          const hasDefaultPaymentMethod = customer.invoice_settings?.default_payment_method;
          console.log(`🔍 [PAYMENT_METHOD_CHECK] Customer default payment method: ${hasDefaultPaymentMethod || 'NONE'}`);
          console.log(`🔍 [PAYMENT_METHOD_CHECK] Customer invoice_settings:`, JSON.stringify(customer.invoice_settings));
          
          if (!hasDefaultPaymentMethod) {
            console.log('⚠️ [PAYMENT_METHOD_CHECK] Customer has no default payment method, attempting to get from subscription invoice');
            
            // Try to get payment method from latest invoice
            // latest_invoice is expanded, so it should be an object
            const latestInvoice = subscription.latest_invoice;
            console.log(`🔍 [PAYMENT_METHOD_CHECK] Latest invoice exists: ${!!latestInvoice}`);
            console.log(`🔍 [PAYMENT_METHOD_CHECK] Latest invoice type: ${typeof latestInvoice}`);
            
            if (latestInvoice && typeof latestInvoice === 'object') {
              console.log(`🔍 [PAYMENT_METHOD_CHECK] Latest invoice ID: ${latestInvoice.id}`);
              console.log(`🔍 [PAYMENT_METHOD_CHECK] Latest invoice payment_intent exists: ${!!latestInvoice.payment_intent}`);
              console.log(`🔍 [PAYMENT_METHOD_CHECK] Latest invoice payment_intent type: ${typeof latestInvoice.payment_intent}`);
              
              // Check if payment_intent exists (it might be expanded or just an ID)
              let paymentIntentId: string | null = null;
              if (latestInvoice.payment_intent) {
                paymentIntentId = typeof latestInvoice.payment_intent === 'string' 
                  ? latestInvoice.payment_intent 
                  : latestInvoice.payment_intent.id;
                console.log(`🔍 [PAYMENT_METHOD_CHECK] PaymentIntent ID: ${paymentIntentId}`);
              } else {
                console.log('⚠️ [PAYMENT_METHOD_CHECK] No payment_intent in latest invoice');
              }
              
              // If payment_intent is expanded, we can get payment_method directly
              let paymentMethodId: string | null = null;
              if (latestInvoice.payment_intent && typeof latestInvoice.payment_intent === 'object') {
                paymentMethodId = latestInvoice.payment_intent.payment_method as string | null;
                console.log(`🔍 [PAYMENT_METHOD_CHECK] Payment method from expanded payment_intent: ${paymentMethodId || 'NONE'}`);
              }
              
              // If not expanded or not found, fetch payment intent
              if (!paymentMethodId && paymentIntentId) {
                console.log(`🔍 [PAYMENT_METHOD_CHECK] Fetching PaymentIntent ${paymentIntentId} to get payment method...`);
                const piResponse = await fetch(
                  `https://api.stripe.com/v1/payment_intents/${paymentIntentId}`,
                  {
                    method: 'GET',
                    headers: {
                      'Authorization': `Bearer ${secretKey}`,
                    },
                  }
                );
                
                console.log(`🔍 [PAYMENT_METHOD_CHECK] PaymentIntent fetch response status: ${piResponse.status}`);
                
                if (piResponse.ok) {
                  const paymentIntent = await piResponse.json();
                  paymentMethodId = paymentIntent.payment_method;
                  console.log(`🔍 [PAYMENT_METHOD_CHECK] Payment method from PaymentIntent: ${paymentMethodId || 'NONE'}`);
                } else {
                  const error = await piResponse.json();
                  console.error(`❌ [PAYMENT_METHOD_CHECK] Failed to fetch PaymentIntent:`, error);
                }
              }
              
              if (paymentMethodId) {
                console.log(`📝 [PAYMENT_METHOD_CHECK] Found payment method ${paymentMethodId} from invoice, attaching to customer`);
                
                // Attach payment method to customer
                const attachFormData = new URLSearchParams();
                attachFormData.append('customer', customerId);
                
                console.log(`🔍 [PAYMENT_METHOD_CHECK] Attaching payment method ${paymentMethodId} to customer ${customerId}...`);
                const attachResponse = await fetch(
                  `https://api.stripe.com/v1/payment_methods/${paymentMethodId}/attach`,
                  {
                    method: 'POST',
                    headers: {
                      'Authorization': `Bearer ${secretKey}`,
                      'Content-Type': 'application/x-www-form-urlencoded',
                    },
                    body: attachFormData.toString(),
                  }
                );
                
                console.log(`🔍 [PAYMENT_METHOD_CHECK] Attach response status: ${attachResponse.status}`);
                
                if (attachResponse.ok) {
                  console.log('✅ [PAYMENT_METHOD_CHECK] Payment method attached to customer');
                  
                  // Set as default payment method
                  const customerUpdateFormData = new URLSearchParams();
                  customerUpdateFormData.append('invoice_settings[default_payment_method]', paymentMethodId);
                  
                  console.log(`🔍 [PAYMENT_METHOD_CHECK] Setting payment method ${paymentMethodId} as default for customer ${customerId}...`);
                  const customerUpdateResponse = await fetch(
                    `https://api.stripe.com/v1/customers/${customerId}`,
                    {
                      method: 'POST',
                      headers: {
                        'Authorization': `Bearer ${secretKey}`,
                        'Content-Type': 'application/x-www-form-urlencoded',
                      },
                      body: customerUpdateFormData.toString(),
                    }
                  );
                  
                  console.log(`🔍 [PAYMENT_METHOD_CHECK] Set default response status: ${customerUpdateResponse.status}`);
                  
                  if (customerUpdateResponse.ok) {
                    const updatedCustomer = await customerUpdateResponse.json();
                    console.log('✅ [PAYMENT_METHOD_CHECK] Payment method set as default for customer');
                    console.log(`🔍 [PAYMENT_METHOD_CHECK] Updated customer default payment method: ${updatedCustomer.invoice_settings?.default_payment_method || 'NONE'}`);
                  } else {
                    const error = await customerUpdateResponse.json();
                    console.error('❌ [PAYMENT_METHOD_CHECK] Could not set payment method as default:', error);
                    console.warn('⚠️ [PAYMENT_METHOD_CHECK] Error details:', JSON.stringify(error));
                  }
                } else {
                  const error = await attachResponse.json();
                  console.error(`❌ [PAYMENT_METHOD_CHECK] Attach failed:`, error);
                  // If already attached, try to set as default anyway
                  if (error.error?.code === 'resource_already_exists') {
                    console.log('ℹ️ [PAYMENT_METHOD_CHECK] Payment method already attached, setting as default');
                    const customerUpdateFormData = new URLSearchParams();
                    customerUpdateFormData.append('invoice_settings[default_payment_method]', paymentMethodId);
                    
                    const customerUpdateResponse = await fetch(
                      `https://api.stripe.com/v1/customers/${customerId}`,
                      {
                        method: 'POST',
                        headers: {
                          'Authorization': `Bearer ${secretKey}`,
                          'Content-Type': 'application/x-www-form-urlencoded',
                        },
                        body: customerUpdateFormData.toString(),
                      }
                    );
                    
                    if (customerUpdateResponse.ok) {
                      console.log('✅ [PAYMENT_METHOD_CHECK] Payment method set as default for customer');
                    } else {
                      const error = await customerUpdateResponse.json();
                      console.error('❌ [PAYMENT_METHOD_CHECK] Failed to set default after attach:', error);
                    }
                  } else {
                    console.warn('⚠️ [PAYMENT_METHOD_CHECK] Could not attach payment method:', error.error?.message);
                    console.warn('⚠️ [PAYMENT_METHOD_CHECK] Full error:', JSON.stringify(error));
                  }
                }
              } else {
                console.warn('⚠️ [PAYMENT_METHOD_CHECK] No payment method found in invoice or PaymentIntent');
                console.warn(`⚠️ [PAYMENT_METHOD_CHECK] Latest invoice keys: ${Object.keys(latestInvoice).join(', ')}`);
              }
            } else {
              console.warn('⚠️ [PAYMENT_METHOD_CHECK] Latest invoice is not an object or is missing');
              console.warn(`⚠️ [PAYMENT_METHOD_CHECK] Latest invoice value: ${JSON.stringify(latestInvoice)}`);
            }
          } else {
            console.log('✅ [PAYMENT_METHOD_CHECK] Customer already has default payment method');
          }
        } else {
          const error = await customerResponse.json();
          console.error('❌ [PAYMENT_METHOD_CHECK] Failed to fetch customer:', error);
        }
      } catch (error: any) {
        // Non-critical - log but continue with upgrade attempt
        console.error('❌ [PAYMENT_METHOD_CHECK] Exception during payment method check:', error);
        console.error('❌ [PAYMENT_METHOD_CHECK] Error stack:', error.stack);
        console.warn('⚠️ [PAYMENT_METHOD_CHECK] Could not check/attach payment method (non-critical):', error.message);
      }
    } else {
      console.warn('⚠️ [PAYMENT_METHOD_CHECK] No customer ID found in subscription');
      console.warn(`⚠️ [PAYMENT_METHOD_CHECK] Subscription customer field: ${JSON.stringify(subscription.customer)}`);
    }
  } else {
    console.log('ℹ️ [PAYMENT_METHOD_CHECK] Not an upgrade, skipping payment method check');
  }

  // Verify customer has default payment method one more time before proceeding
  if (isUpgrade) {
    const customerId = subscription.customer;
    if (customerId) {
      try {
        const verifyResponse = await fetch(
          `https://api.stripe.com/v1/customers/${customerId}`,
          {
            method: 'GET',
            headers: {
              'Authorization': `Bearer ${secretKey}`,
            },
          }
        );
        
        if (verifyResponse.ok) {
          const customer = await verifyResponse.json();
          const hasDefault = customer.invoice_settings?.default_payment_method;
          console.log(`🔍 [UPDATE_SUBSCRIPTION] Final check - Customer default payment method: ${hasDefault || 'NONE'}`);
          if (!hasDefault) {
            console.error('❌ [UPDATE_SUBSCRIPTION] WARNING: Customer still has no default payment method after attachment attempt!');
            console.error('❌ [UPDATE_SUBSCRIPTION] This will likely cause the subscription update to fail.');
          }
        }
      } catch (e) {
        console.warn('⚠️ [UPDATE_SUBSCRIPTION] Could not verify customer payment method:', e);
      }
    }
  }

  if (data.newPriceId && data.itemId) {
    // IMPORTANT: For upgrades/downgrades, schedule the change for the next billing cycle
    // NOT charge prorated amounts immediately
    const isUpgrade = data.isDowngrade !== true && data.newPriceId;
    const isDowngrade = data.isDowngrade === true;
    const customerId = subscription.customer;
    
    console.log('🔍 [SUBSCRIPTION_UPDATE] Processing plan change');
    console.log(`   Is Upgrade: ${isUpgrade}`);
    console.log(`   Is Downgrade: ${isDowngrade}`);
    console.log(`   New Price ID: ${data.newPriceId}`);
    console.log(`   Item ID: ${data.itemId}`);
    console.log(`   Current period end: ${subscription.current_period_end ? new Date(subscription.current_period_end * 1000).toISOString() : 'N/A'}`);
    // STRATEGY: Schedule change for next billing cycle using subscription schedules
    // This ensures the new price takes effect at the next billing cycle
    // without charging prorated amounts immediately
    
    console.log('📅 [SUBSCRIPTION_UPDATE] Scheduling plan change for next billing cycle');
    
    // Get subscription details with expanded schedule
    const subResponse = await fetch(
      `https://api.stripe.com/v1/subscriptions/${data.subscriptionId}?expand[]=schedule`,
      {
        method: 'GET',
        headers: { 'Authorization': `Bearer ${secretKey}` },
      }
    );
    
    if (!subResponse.ok) {
      const error = await subResponse.json();
      console.error('❌ [SUBSCRIPTION_UPDATE] Failed to get subscription with schedule:', error);
      throw new Error(error.error?.message || 'Failed to get subscription with schedule');
    }
    
    const subscriptionWithSchedule = await subResponse.json();
    // Use current_period_end or fall back to billing_cycle_anchor
    const currentPeriodEnd =
      subscriptionWithSchedule.current_period_end ||
      subscriptionWithSchedule.billing_cycle_anchor;
    if (!currentPeriodEnd) {
      throw new Error(
        'Subscription has neither current_period_end nor billing_cycle_anchor',
      );
    }
    
    console.log(`   Current period ends: ${new Date(currentPeriodEnd * 1000).toISOString()}`);
    
    // Check if subscription already has a schedule
    let existingScheduleId: string | null = null;
    if (subscriptionWithSchedule.schedule) {
      existingScheduleId = typeof subscriptionWithSchedule.schedule === 'string' 
        ? subscriptionWithSchedule.schedule 
        : subscriptionWithSchedule.schedule.id;
      console.log(`📋 [SUBSCRIPTION_UPDATE] Found existing schedule: ${existingScheduleId}`);
      
      // Release existing schedule first
      console.log(`📋 [SUBSCRIPTION_UPDATE] Releasing existing schedule: ${existingScheduleId}`);
      try {
        await fetch(
          `https://api.stripe.com/v1/subscription_schedules/${existingScheduleId}/release`,
          {
            method: 'POST',
            headers: { 'Authorization': `Bearer ${secretKey}` },
          }
        );
        console.log('✅ [SUBSCRIPTION_UPDATE] Released existing schedule');
        // Wait briefly for Stripe to process
        await new Promise(resolve => setTimeout(resolve, 1000));
      } catch (e: any) {
        console.warn('⚠️ [SUBSCRIPTION_UPDATE] Could not release schedule (may already be released):', e.message);
      }
    }
    
    // Create a new subscription schedule from the existing subscription
    console.log('📝 [SUBSCRIPTION_UPDATE] Creating new subscription schedule from subscription');
    
    const createFormData = new URLSearchParams();
    createFormData.append('from_subscription', data.subscriptionId);
    
    const createResponse = await fetch(
      'https://api.stripe.com/v1/subscription_schedules',
      {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: createFormData.toString(),
      }
    );
    
    if (!createResponse.ok) {
      const error = await createResponse.json();
      console.error('❌ [SUBSCRIPTION_UPDATE] Failed to create schedule from subscription:', error);
      // Try fallback: update subscription item with no proration
      console.log('🔄 [SUBSCRIPTION_UPDATE] Trying fallback: immediate price change with no proration');
      return await updateSubscriptionItemWithNoProration(secretKey, data, subscription);
    }
    
    const schedule = await createResponse.json();
    console.log(`✅ [SUBSCRIPTION_UPDATE] Created schedule from subscription: ${schedule.id}`);
    
    // Update the schedule to change price at next billing cycle
    console.log('🔄 [SUBSCRIPTION_UPDATE] Configuring schedule to change price at next billing cycle');
    
    // Get current phases
    const currentPhases = schedule.phases || [];
    
    // Build update with current phase (until period end) and new phase (with new price)
    const updateFormData = new URLSearchParams();
    updateFormData.append('end_behavior', 'release');
    
    // Phase 0: Current phase (keep current price until period end)
    if (currentPhases.length > 0) {
      const currentPhase = currentPhases[0];
      const items = currentPhase.items || [];
      
      items.forEach((item: any, idx: number) => {
        updateFormData.append(`phases[0][items][${idx}][price]`, item.price);
        if (item.quantity) {
          updateFormData.append(`phases[0][items][${idx}][quantity]`, String(item.quantity));
        }
      });
      
      updateFormData.append('phases[0][start_date]', String(currentPhase.start_date));
      updateFormData.append('phases[0][end_date]', String(currentPeriodEnd));
    }
    
    // Phase 1: New phase with updated price (starts at next billing cycle)
    updateFormData.append('phases[1][items][0][price]', data.newPriceId);
    updateFormData.append('phases[1][start_date]', String(currentPeriodEnd));
    updateFormData.append('phases[1][iterations]', '1');
    
    // Add metadata
    if (data.metadata) {
      Object.entries(data.metadata).forEach(([key, value]) => {
        updateFormData.append(`metadata[${key}]`, String(value));
      });
    }
    
    // Add specific metadata for tracking
    updateFormData.append('metadata[plan_change_type]', isUpgrade ? 'upgrade' : 'downgrade');
    updateFormData.append('metadata[plan_change_scheduled_at]', new Date().toISOString());
    updateFormData.append('metadata[plan_change_effective_from]', new Date(currentPeriodEnd * 1000).toISOString());
    
    const updateResponse = await fetch(
      `https://api.stripe.com/v1/subscription_schedules/${schedule.id}`,
      {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: updateFormData.toString(),
      }
    );
    
    if (!updateResponse.ok) {
      const error = await updateResponse.json();
      console.error('❌ [SUBSCRIPTION_UPDATE] Failed to update schedule with new phase:', error);
      
      // Try fallback: update subscription item with no proration (change takes effect immediately but no charge)
      console.log('🔄 [SUBSCRIPTION_UPDATE] Trying fallback: immediate price change with no proration');
      return await updateSubscriptionItemWithNoProration(secretKey, data, subscription);
    }
    
    const updatedSchedule = await updateResponse.json();
    console.log(`✅ [SUBSCRIPTION_UPDATE] Schedule updated: ${updatedSchedule.id}`);
    console.log(`   Next phase starts: ${new Date(currentPeriodEnd * 1000).toISOString()}`);
    
    // Update subscription metadata to track the scheduled change
    try {
      const metaFormData = new URLSearchParams();
      metaFormData.append('metadata[plan_change_scheduled]', 'true');
      metaFormData.append('metadata[plan_change_to_price]', data.newPriceId);
      metaFormData.append('metadata[plan_change_schedule_id]', updatedSchedule.id);
      metaFormData.append('metadata[plan_change_effective_date]', new Date(currentPeriodEnd * 1000).toISOString());
      
      if (data.metadata?.plan_type) {
        metaFormData.append('metadata[plan_change_to_plan]', data.metadata.plan_type);
      }
      
      await fetch(
        `https://api.stripe.com/v1/subscriptions/${data.subscriptionId}`,
        {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${secretKey}`,
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: metaFormData.toString(),
        }
      );
      console.log('✅ [SUBSCRIPTION_UPDATE] Subscription metadata updated');
    } catch (e) {
      console.warn('⚠️ [SUBSCRIPTION_UPDATE] Could not update subscription metadata (non-critical)');
    }
    
    return {
      ...subscriptionWithSchedule,
      schedule_id: updatedSchedule.id,
      schedule_status: updatedSchedule.status,
      current_period_end: currentPeriodEnd,
      plan_change_effective_date: new Date(currentPeriodEnd * 1000).toISOString(),
      note: `Plan change scheduled for next billing cycle (${new Date(currentPeriodEnd * 1000).toLocaleDateString()}). You will be charged the ${isUpgrade ? 'higher' : 'lower'} amount starting from that date.`,
    };
  }

  // Handle other updates (metadata, cancel_at_period_end, etc.)
  const formData = new URLSearchParams();
  
  if (data.cancelAtPeriodEnd !== undefined) {
    formData.append('cancel_at_period_end', String(data.cancelAtPeriodEnd));
  }
  if (data.metadata) {
    Object.entries(data.metadata).forEach(([key, value]) => {
      formData.append(`metadata[${key}]`, String(value));
    });
  }

  if (formData.toString()) {
    try {
      const response = await fetch(
        `https://api.stripe.com/v1/subscriptions/${data.subscriptionId}`,
        {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${secretKey}`,
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: formData.toString(),
        }
      );

      if (!response.ok) {
        const error = await response.json();
        console.error('❌ Failed to update subscription:', error);
        throw new Error(error.error?.message || 'Failed to update subscription');
      }

      const result = await response.json();
      console.log('✅ Subscription updated successfully');
      return result;
    } catch (error) {
      console.error('❌ Error updating subscription:', error);
      throw error;
    }
  }

  // If no updates, just return current subscription
  try {
    return await getStripeSubscription(secretKey, data.subscriptionId);
  } catch (error) {
    console.error('❌ Error getting subscription:', error);
    throw new Error(`Failed to get subscription: ${error.message}`);
  }
}

// Fallback function: Update subscription item with no proration (immediate change, no charge)
async function updateSubscriptionItemWithNoProration(secretKey: string, data: any, subscription: any) {
  console.log('🔄 [FALLBACK] Using fallback: immediate price change with no proration');
  
  const isUpgrade = data.isDowngrade !== true;
  
  try {
    // Update subscription item with new price, no proration
    const itemFormData = new URLSearchParams();
    itemFormData.append('price', data.newPriceId);
    itemFormData.append('proration_behavior', 'none'); // No proration = no immediate charge
    
    const itemResponse = await fetch(
      `https://api.stripe.com/v1/subscription_items/${data.itemId}`,
      {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: itemFormData.toString(),
      }
    );
    
    if (!itemResponse.ok) {
      const error = await itemResponse.json();
      console.error('❌ [FALLBACK] Failed to update subscription item:', error);
      throw new Error(error.error?.message || 'Failed to change subscription price');
    }
    
    console.log('✅ [FALLBACK] Subscription item price updated (no proration)');
    
    // Update subscription metadata
    const metaFormData = new URLSearchParams();
    metaFormData.append('metadata[plan_type]', data.metadata?.plan_type || (isUpgrade ? 'premium' : 'basic'));
    metaFormData.append('metadata[plan_change_applied]', 'immediate_no_proration');
    metaFormData.append('metadata[plan_change_date]', new Date().toISOString());
    metaFormData.append('metadata[plan_change_note]', 'Price changed immediately with no proration. Next billing will be at the new price.');
    
    await fetch(
      `https://api.stripe.com/v1/subscriptions/${data.subscriptionId}`,
      {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${secretKey}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: metaFormData.toString(),
      }
    );
    
    // Get the updated subscription
    const updatedSubscription = await getStripeSubscription(secretKey, data.subscriptionId);
    
    console.log('✅ [FALLBACK] Plan change completed successfully (fallback method)');
    
    return {
      ...updatedSubscription,
      schedule_id: null,
      schedule_status: 'immediate_change_no_proration',
      note: `Plan changed immediately with no proration. You will be charged the ${isUpgrade ? 'higher' : 'lower'} amount starting from your next billing cycle (${updatedSubscription.current_period_end ? new Date(updatedSubscription.current_period_end * 1000).toLocaleDateString() : 'next invoice'}).`,
    };
  } catch (error: any) {
    console.error('❌ [FALLBACK] Fallback method failed:', error);
    throw new Error(`Failed to process plan change: ${error.message}`);
  }
}

// Schedule subscription change at period end using Subscription Schedules
// This is a simplified, more robust implementation
async function scheduleSubscriptionChange(secretKey: string, data: any) {
  const { subscriptionId, itemId, newPriceId, metadata } = data;
  
  console.log('📅 [SCHEDULE_CHANGE] Scheduling subscription change');
  console.log(`   Subscription ID: ${subscriptionId}`);
  console.log(`   Item ID: ${itemId}`);
  console.log(`   New Price ID: ${newPriceId}`);
  
  // Validate required parameters
  if (!subscriptionId) throw new Error('subscriptionId is required');
  if (!itemId) throw new Error('itemId is required');
  if (!newPriceId) throw new Error('newPriceId is required');
  
  // Get subscription with expanded schedule
  const subResponse = await fetch(
    `https://api.stripe.com/v1/subscriptions/${subscriptionId}?expand[]=schedule`,
    {
      method: 'GET',
      headers: { 'Authorization': `Bearer ${secretKey}` },
    }
  );
  
  if (!subResponse.ok) {
    const error = await subResponse.json();
    console.error('❌ [SCHEDULE_CHANGE] Failed to get subscription:', error);
    throw new Error(error.error?.message || 'Failed to get subscription');
  }
  
  const subscription = await subResponse.json();
  
  // Handle incomplete subscriptions
  if (['incomplete', 'incomplete_expired'].includes(subscription.status)) {
    console.log(`⚠️ [SCHEDULE_CHANGE] Subscription is ${subscription.status}, cannot schedule.`);
    throw new Error(`Subscription is ${subscription.status}. Cannot schedule changes.`);
  }
  
  // Use current_period_end when available; fall back to billing_cycle_anchor for
  // older sandbox/live subscriptions that were created before current_period_end
  // was introduced (or in trials).
  const currentPeriodEnd =
    subscription.current_period_end || subscription.billing_cycle_anchor;

  if (!currentPeriodEnd) {
    throw new Error(
      'Subscription has neither current_period_end nor billing_cycle_anchor',
    );
  }
  
  console.log(`   Period ends: ${new Date(currentPeriodEnd * 1000).toISOString()}`);
  
  // Release any existing schedule
  if (subscription.schedule) {
    const scheduleId = typeof subscription.schedule === 'string' 
      ? subscription.schedule 
      : subscription.schedule.id;
    console.log(`📋 [SCHEDULE_CHANGE] Releasing existing schedule: ${scheduleId}`);
    
    try {
      await fetch(
        `https://api.stripe.com/v1/subscription_schedules/${scheduleId}/release`,
        {
          method: 'POST',
          headers: { 'Authorization': `Bearer ${secretKey}` },
        }
      );
      console.log('✅ [SCHEDULE_CHANGE] Released existing schedule');
      await new Promise(resolve => setTimeout(resolve, 1000));
    } catch (e: any) {
      console.warn('⚠️ [SCHEDULE_CHANGE] Could not release schedule:', e.message);
    }
  }
  
  // Create new schedule
  console.log('📝 [SCHEDULE_CHANGE] Creating subscription schedule from subscription');
  
  const createFormData = new URLSearchParams();
  createFormData.append('from_subscription', subscriptionId);
  
  const createResponse = await fetch(
    'https://api.stripe.com/v1/subscription_schedules',
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: createFormData.toString(),
    }
  );
  
  if (!createResponse.ok) {
    const error = await createResponse.json();
    console.error('❌ [SCHEDULE_CHANGE] Failed to create schedule:', error);
    throw new Error(error.error?.message || 'Failed to create subscription schedule');
  }
  
  const schedule = await createResponse.json();
  console.log(`✅ [SCHEDULE_CHANGE] Created schedule: ${schedule.id}`);
  
  // Update schedule to add new phase
  console.log('🔄 [SCHEDULE_CHANGE] Adding new phase to schedule');
  
  const currentPhases = schedule.phases || [];
  const updateFormData = new URLSearchParams();
  updateFormData.append('end_behavior', 'release');
  
  // Current phase
  if (currentPhases.length > 0) {
    const currentPhase = currentPhases[0];
    const items = currentPhase.items || [];
    
    items.forEach((item: any, idx: number) => {
      updateFormData.append(`phases[0][items][${idx}][price]`, item.price);
      if (item.quantity) {
        updateFormData.append(`phases[0][items][${idx}][quantity]`, String(item.quantity));
      }
    });
    
    updateFormData.append('phases[0][start_date]', String(currentPhase.start_date));
    updateFormData.append('phases[0][end_date]', String(currentPeriodEnd));
  }
  
  // New phase with new price
  updateFormData.append('phases[1][items][0][price]', newPriceId);
  updateFormData.append('phases[1][start_date]', String(currentPeriodEnd));
  updateFormData.append('phases[1][iterations]', '1');
  
  // Add metadata
  if (metadata) {
    Object.entries(metadata).forEach(([key, value]) => {
      updateFormData.append(`metadata[${key}]`, String(value));
    });
  }
  
  const updateResponse = await fetch(
    `https://api.stripe.com/v1/subscription_schedules/${schedule.id}`,
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: updateFormData.toString(),
    }
  );
  
  if (!updateResponse.ok) {
    const error = await updateResponse.json();
    console.error('❌ [SCHEDULE_CHANGE] Failed to update schedule:', error);
    throw new Error(error.error?.message || 'Failed to update subscription schedule');
  }
  
  const updatedSchedule = await updateResponse.json();
  console.log(`✅ [SCHEDULE_CHANGE] Schedule updated: ${updatedSchedule.id}`);
  
  return {
    ...subscription,
    schedule_id: updatedSchedule.id,
    schedule_status: updatedSchedule.status,
    current_period_end: currentPeriodEnd,
    plan_change_effective_date: new Date(currentPeriodEnd * 1000).toISOString(),
  };
}

// Create setup intent
async function createSetupIntent(secretKey: string, data: any) {
  const formData = new URLSearchParams();
  formData.append('customer', data.customerId);
  formData.append('payment_method_types[]', 'card');
  formData.append('usage', 'off_session');
  
  if (data.metadata) {
    Object.entries(data.metadata).forEach(([key, value]) => {
      formData.append(`metadata[${key}]`, String(value));
    });
  }

  const response = await fetch('https://api.stripe.com/v1/setup_intents', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to create setup intent');
  }

  return await response.json();
}

// Get Stripe invoice with payment intent expanded
async function getStripeInvoice(secretKey: string, invoiceId: string) {
  const response = await fetch(
    `https://api.stripe.com/v1/invoices/${invoiceId}?expand[]=payment_intent`,
    {
      method: 'GET',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
      },
    }
  );

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to get invoice');
  }

  return await response.json();
}

// Finalize Stripe invoice to create payment intent
async function finalizeStripeInvoice(secretKey: string, invoiceId: string) {
  const response = await fetch(
    `https://api.stripe.com/v1/invoices/${invoiceId}/finalize?expand[]=payment_intent`,
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
      },
    }
  );

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to finalize invoice');
  }

  return await response.json();
}

// Create PaymentIntent for an invoice that doesn't have one
// This happens when subscription is created without a default payment method
// NOTE: Stripe doesn't support 'invoice' parameter when creating PaymentIntent
// We'll pay the invoice separately after PaymentIntent succeeds
async function createPaymentIntentForInvoice(secretKey: string, data: any) {
  const { invoiceId, customerId, amount, currency, subscriptionId } = data;
  
  console.log(`Creating PaymentIntent for invoice ${invoiceId}, amount: ${amount}, currency: ${currency}`);
  console.log(`📝 Note: Invoice will be paid after PaymentIntent succeeds`);
  
  const formData = new URLSearchParams();
  formData.append('amount', String(amount));
  formData.append('currency', currency || 'cad');
  formData.append('customer', customerId);
  // NOTE: Stripe API doesn't accept 'invoice' parameter when creating PaymentIntent
  // We'll pay the invoice separately using invoice.pay() after PaymentIntent succeeds
  formData.append('payment_method_types[]', 'card');
  formData.append('setup_future_usage', 'off_session'); // Save the payment method for future use
  formData.append('metadata[invoice_id]', invoiceId);
  if (subscriptionId) {
    formData.append('metadata[subscription_id]', subscriptionId);
  }

  const response = await fetch('https://api.stripe.com/v1/payment_intents', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    console.error('Failed to create PaymentIntent:', error);
    throw new Error(error.error?.message || 'Failed to create payment intent');
  }

  const paymentIntent = await response.json();
  console.log('✅ PaymentIntent created:', paymentIntent.id);
  console.log(`   Invoice: ${invoiceId}`);
  console.log(`   Amount: ${amount} ${currency || 'cad'}`);
  console.log(`   Note: Invoice will be paid separately after PaymentIntent succeeds`);
  
  return paymentIntent;
}

// Get Stripe PaymentIntent
async function getStripePaymentIntent(secretKey: string, paymentIntentId: string) {
  const response = await fetch(
    `https://api.stripe.com/v1/payment_intents/${paymentIntentId}`,
    {
      method: 'GET',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
      },
    }
  );

  if (!response.ok) {
    const error = await response.json();
    throw new Error(error.error?.message || 'Failed to get payment intent');
  }

  return await response.json();
}

// Pay invoice using payment method from PaymentIntent
// This is called after PaymentIntent succeeds to pay the invoice and activate subscription
async function payStripeInvoice(secretKey: string, data: any) {
  const { invoiceId, paymentMethodId, customerId } = data;
  
  console.log(`Paying invoice ${invoiceId} with payment method ${paymentMethodId}`);
  
  const formData = new URLSearchParams();
  formData.append('payment_method', paymentMethodId);
  
  const response = await fetch(
    `https://api.stripe.com/v1/invoices/${invoiceId}/pay`,
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${secretKey}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: formData.toString(),
    }
  );
  
  if (!response.ok) {
    const error = await response.json();
    console.error('Failed to pay invoice:', error);
    throw new Error(error.error?.message || 'Failed to pay invoice');
  }
  
  const invoice = await response.json();
  console.log('✅ Invoice paid successfully');
  console.log(`   Invoice ID: ${invoice.id}`);
  console.log(`   Invoice status: ${invoice.status}`);
  console.log(`   Subscription ID: ${invoice.subscription}`);
  
  // CRITICAL: Attach payment method to customer as default for future charges (upgrades, renewals)
  // This ensures upgrades work without needing to collect payment again
  if (customerId && paymentMethodId) {
    try {
      // First, attach the payment method to the customer
      const attachFormData = new URLSearchParams();
      attachFormData.append('customer', customerId);
      
      const attachResponse = await fetch(
        `https://api.stripe.com/v1/payment_methods/${paymentMethodId}/attach`,
        {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${secretKey}`,
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: attachFormData.toString(),
        }
      );
      
      if (attachResponse.ok) {
        console.log('✅ Payment method attached to customer');
        
        // Set as default payment method for the customer
        const customerFormData = new URLSearchParams();
        customerFormData.append('invoice_settings[default_payment_method]', paymentMethodId);
        
        const customerResponse = await fetch(
          `https://api.stripe.com/v1/customers/${customerId}`,
          {
            method: 'POST',
            headers: {
              'Authorization': `Bearer ${secretKey}`,
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: customerFormData.toString(),
          }
        );
        
        if (customerResponse.ok) {
          console.log('✅ Payment method set as default for customer');
          console.log(`   Customer ID: ${customerId}`);
          console.log(`   Default payment method: ${paymentMethodId}`);
        } else {
          const error = await customerResponse.json();
          console.warn('⚠️ Could not set payment method as default (non-critical):', error.error?.message);
        }
      } else {
        const error = await attachResponse.json();
        // If already attached, that's fine
        if (error.error?.code !== 'resource_already_exists') {
          console.warn('⚠️ Could not attach payment method to customer (non-critical):', error.error?.message);
        } else {
          console.log('ℹ️ Payment method already attached to customer');
          
          // Still try to set as default
          const customerFormData = new URLSearchParams();
          customerFormData.append('invoice_settings[default_payment_method]', paymentMethodId);
          
          const customerResponse = await fetch(
            `https://api.stripe.com/v1/customers/${customerId}`,
            {
              method: 'POST',
              headers: {
                'Authorization': `Bearer ${secretKey}`,
                'Content-Type': 'application/x-www-form-urlencoded',
              },
              body: customerFormData.toString(),
            }
          );
          
          if (customerResponse.ok) {
            console.log('✅ Payment method set as default for customer');
          }
        }
      }
    } catch (error: any) {
      // Non-critical - payment succeeded, this is just for future convenience
      console.warn('⚠️ Could not attach payment method to customer (non-critical):', error.message);
    }
  }
  
  return invoice;
}

// Add subscription item (for addons)
// Stripe API: POST /v1/subscription_items
// Parameters: subscription, price, quantity (NOT items[0][price])
async function addSubscriptionItem(secretKey: string, data: any) {
  if (!data.subscriptionId || !data.priceId) {
    throw new Error('subscriptionId and priceId are required');
  }

  const formData = new URLSearchParams();
  // Correct Stripe API format for subscription_items
  formData.append('subscription', data.subscriptionId);
  formData.append('price', data.priceId);  // NOT items[0][price]
  if (data.quantity) {
    formData.append('quantity', String(data.quantity));  // NOT items[0][quantity]
  }
  if (data.prorationBehavior) {
    formData.append('proration_behavior', data.prorationBehavior);
  } else {
    formData.append('proration_behavior', 'always_invoice');
  }

  console.log(`📦 Adding subscription item: subscription=${data.subscriptionId}, price=${data.priceId}`);

  const response = await fetch('https://api.stripe.com/v1/subscription_items', {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${secretKey}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: formData.toString(),
  });

  if (!response.ok) {
    const error = await response.json();
    console.error('❌ Failed to add subscription item:', error);
    throw new Error(error.error?.message || 'Failed to add subscription item');
  }

  const result = await response.json();
  console.log(`✅ Subscription item added successfully: ${result.id}`);
  return result;
}

// Remove subscription item (for canceling addons)
async function removeSubscriptionItem(secretKey: string, data: any) {
  if (!data.itemId) {
    throw new Error('itemId is required');
  }

  // If cancelAtPeriodEnd is true, we keep the item in Stripe but mark it for deletion
  // The webhook will handle actual deletion when the billing period ends
  if (data.cancelAtPeriodEnd === true) {
    const subscriptionId = data.subscriptionId;
    if (!subscriptionId) {
      throw new Error('subscriptionId is required for cancelAtPeriodEnd');
    }

    // Get subscription to find current period end
    const subscription = await getStripeSubscription(secretKey, subscriptionId);
    const currentPeriodEnd = subscription.current_period_end;
    
    console.log(`📅 Scheduling item removal at period end: ${new Date(currentPeriodEnd * 1000).toISOString()}`);
    console.log(`   Item ${data.itemId} will remain active until period end`);
    
    // Don't delete the item from Stripe - keep it active until period end
    // The webhook will handle deletion when subscription.updated fires at period end
    // This ensures the customer gets the full value they paid for
    return {
      id: data.itemId,
      deleted: false,
      cancel_at_period_end: true,
      canceled_at: currentPeriodEnd,
      note: 'Item will be removed at period end via webhook',
    };
  } else {
    // Delete immediately
    const response = await fetch(
      `https://api.stripe.com/v1/subscription_items/${data.itemId}`,
      {
        method: 'DELETE',
        headers: {
          'Authorization': `Bearer ${secretKey}`,
        },
      }
    );

    if (!response.ok) {
      const error = await response.json();
      console.error('❌ Failed to remove subscription item:', error);
      throw new Error(error.error?.message || 'Failed to remove subscription item');
    }

    const result = await response.json();
    console.log(`✅ Subscription item removed immediately: ${data.itemId}`);
    return result;
  }
}


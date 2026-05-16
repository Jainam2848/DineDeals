-- ============================================
-- FIX: Restrict Restaurant Owners from Viewing Recurring Coupons Without Subscription
-- ============================================
-- This fix updates the RLS policy so restaurant owners can ONLY view/manage
-- their recurring coupons if they have:
-- 1. Active premium subscription, OR
-- 2. Active subscription with recurring coupons addon
-- ============================================
-- This ensures restaurants without proper subscriptions cannot see
-- recurring coupons in their dashboard, even if they created them before
-- ============================================

-- Drop the existing policy that allows all restaurant owners to see their coupons
DROP POLICY IF EXISTS "Restaurant owners can manage own recurring coupons" ON recurring_coupons;

-- Create updated policy that requires subscription for viewing/managing
-- This policy allows restaurant owners to SELECT, UPDATE, DELETE their recurring coupons
-- ONLY if they have premium subscription or addon
CREATE POLICY "Restaurant owners can manage own recurring coupons"
  ON recurring_coupons FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM restaurants r
      WHERE r.id = recurring_coupons.restaurant_id
      AND r.owner_id = auth.uid()
      AND (
        -- Has active premium subscription
        EXISTS (
          SELECT 1 FROM subscriptions s
          WHERE s.restaurant_id = r.id
          AND s.plan_type = 'premium'
          AND s.status IN ('active', 'trialing')
        )
        OR
        -- OR has active subscription with recurring coupons addon (basic or premium)
        EXISTS (
          SELECT 1 FROM subscriptions s
          INNER JOIN subscription_addons sa ON sa.subscription_id = s.id
          WHERE s.restaurant_id = r.id
          AND s.status IN ('active', 'trialing')
          AND sa.addon_type = 'recurring_coupons'
          AND (sa.cancel_at_period_end = false OR sa.cancel_at_period_end IS NULL)
        )
        OR
        -- OR if restaurant has canceled premium subscription still within billing period
        EXISTS (
          SELECT 1 FROM subscriptions s
          WHERE s.restaurant_id = r.id
          AND s.plan_type = 'premium'
          AND s.status = 'canceled'
          AND s.cancel_at_period_end = true
          AND s.current_period_end IS NOT NULL
          AND s.current_period_end > NOW()
        )
      )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM restaurants r
      WHERE r.id = recurring_coupons.restaurant_id
      AND r.owner_id = auth.uid()
      AND (
        -- Has active premium subscription
        EXISTS (
          SELECT 1 FROM subscriptions s
          WHERE s.restaurant_id = r.id
          AND s.plan_type = 'premium'
          AND s.status IN ('active', 'trialing')
        )
        OR
        -- OR has active subscription with recurring coupons addon (basic or premium)
        EXISTS (
          SELECT 1 FROM subscriptions s
          INNER JOIN subscription_addons sa ON sa.subscription_id = s.id
          WHERE s.restaurant_id = r.id
          AND s.status IN ('active', 'trialing')
          AND sa.addon_type = 'recurring_coupons'
          AND (sa.cancel_at_period_end = false OR sa.cancel_at_period_end IS NULL)
        )
        OR
        -- OR if restaurant has canceled premium subscription still within billing period
        EXISTS (
          SELECT 1 FROM subscriptions s
          WHERE s.restaurant_id = r.id
          AND s.plan_type = 'premium'
          AND s.status = 'canceled'
          AND s.cancel_at_period_end = true
          AND s.current_period_end IS NOT NULL
          AND s.current_period_end > NOW()
        )
      )
    )
  );

-- ============================================
-- VERIFICATION
-- ============================================
-- After running this, verify the policy exists:
-- SELECT * FROM pg_policies WHERE tablename = 'recurring_coupons';
-- 
-- The policy should show:
-- - policyname: "Restaurant owners can manage own recurring coupons"
-- - cmd: "ALL" (covers SELECT, INSERT, UPDATE, DELETE)
-- - qual: Should include subscription checks
-- 
-- Test that restaurants without premium/addon cannot see their recurring coupons:
-- 1. Log in as restaurant owner without premium subscription
-- 2. Try to view recurring coupons in dashboard
-- 3. Should see empty list or error
-- 
-- Test that restaurants with premium/addon CAN see their recurring coupons:
-- 1. Log in as restaurant owner with premium subscription
-- 2. Try to view recurring coupons in dashboard
-- 3. Should see all their recurring coupons







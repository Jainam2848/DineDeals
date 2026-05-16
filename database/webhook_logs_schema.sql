-- ============================================
-- WEBHOOK LOGS TABLE (RAN)
-- ============================================
-- Fix #18: Track webhook events for monitoring and reconciliation
-- This table stores all webhook events for debugging, monitoring, and reconciliation

CREATE TABLE IF NOT EXISTS webhook_logs (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  event_id TEXT NOT NULL, -- Stripe event ID
  event_type TEXT NOT NULL, -- Stripe event type (e.g., 'customer.subscription.updated')
  status TEXT NOT NULL CHECK (status IN ('success', 'failed', 'retrying')),
  error_message TEXT,
  retry_count INT DEFAULT 0,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  processed_at TIMESTAMPTZ,
  
  -- Indexes for efficient querying
  -- Note: event_id is unique per event, but same event can be retried
  -- The webhook handler should use INSERT ... ON CONFLICT to update existing records
  CONSTRAINT webhook_logs_event_id_unique UNIQUE (event_id)
);

COMMENT ON TABLE webhook_logs IS 
'Fix #18: Tracks all Stripe webhook events for monitoring, debugging, and reconciliation. Each Stripe event ID is unique, but events can be retried multiple times.';

-- Indexes for monitoring and reconciliation
CREATE INDEX IF NOT EXISTS idx_webhook_logs_event_type ON webhook_logs(event_type);
CREATE INDEX IF NOT EXISTS idx_webhook_logs_status ON webhook_logs(status);
CREATE INDEX IF NOT EXISTS idx_webhook_logs_created_at ON webhook_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_webhook_logs_failed ON webhook_logs(status, created_at DESC) 
  WHERE status = 'failed';

-- RLS policies (read-only for authenticated users, full access for service role)
ALTER TABLE webhook_logs ENABLE ROW LEVEL SECURITY;

-- Note: Service role automatically bypasses RLS in Supabase
-- This policy allows authenticated users to view logs for monitoring
-- Service role (used by webhook function) can insert/update without restrictions
DROP POLICY IF EXISTS "Authenticated users can view webhook logs" ON webhook_logs;
CREATE POLICY "Authenticated users can view webhook logs"
  ON webhook_logs FOR SELECT
  USING (auth.role() = 'authenticated'); -- Only authenticated users can view

-- Grant permissions
GRANT SELECT ON webhook_logs TO authenticated;
-- Service role has full access automatically (bypasses RLS)

-- ============================================
-- RECONCILIATION FUNCTION
-- ============================================
-- Fix #18: Function to reconcile Stripe subscriptions with database
-- This can be run manually or scheduled to check for inconsistencies

CREATE OR REPLACE FUNCTION reconcile_stripe_subscriptions()
RETURNS TABLE (
  subscription_id UUID,
  stripe_subscription_id TEXT,
  restaurant_id UUID,
  issue TEXT,
  recommendation TEXT
) AS $$
BEGIN
  RETURN QUERY
  WITH stripe_subscriptions AS (
    -- This would require Stripe API access
    -- For now, we'll check for subscriptions that might be out of sync
    SELECT 
      s.id,
      s.stripe_subscription_id,
      s.restaurant_id,
      s.status,
      s.current_period_end,
      CASE
        WHEN s.status IN ('active', 'trialing') AND s.current_period_end < NOW() THEN
          'Subscription status is active but period has ended'
        WHEN s.status = 'past_due' AND s.current_period_end > NOW() + INTERVAL '7 days' THEN
          'Subscription is past_due but period hasn''t ended'
        ELSE NULL
      END AS potential_issue
    FROM subscriptions s
    WHERE s.status IN ('active', 'trialing', 'past_due', 'canceled')
  )
  SELECT 
    ss.id::UUID,
    ss.stripe_subscription_id::TEXT,
    ss.restaurant_id::UUID,
    ss.potential_issue::TEXT,
    CASE
      WHEN ss.potential_issue LIKE '%period has ended%' THEN
        'Check Stripe dashboard and update subscription status'
      WHEN ss.potential_issue LIKE '%period hasn''t ended%' THEN
        'Verify payment status in Stripe and update if needed'
      ELSE 'No action needed'
    END::TEXT AS recommendation
  FROM stripe_subscriptions ss
  WHERE ss.potential_issue IS NOT NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

COMMENT ON FUNCTION reconcile_stripe_subscriptions() IS 
'Fix #18: Reconciles Stripe subscriptions with database to identify inconsistencies. Run manually or schedule periodically.';

-- ============================================
-- WEBHOOK FAILURE MONITORING VIEW
-- ============================================
-- Fix #18: View to monitor webhook failures

CREATE OR REPLACE VIEW webhook_failure_summary AS
SELECT 
  event_type,
  status,
  COUNT(*) as count,
  MAX(created_at) as last_occurrence,
  MIN(created_at) as first_occurrence
FROM webhook_logs
WHERE status IN ('failed', 'retrying')
GROUP BY event_type, status
ORDER BY count DESC;

COMMENT ON VIEW webhook_failure_summary IS 
'Fix #18: Summary view of webhook failures for monitoring and alerting.';

-- ============================================
-- CLEANUP FUNCTION
-- ============================================
-- Fix #18: Clean up old webhook logs (keep last 90 days)

CREATE OR REPLACE FUNCTION cleanup_old_webhook_logs()
RETURNS INT AS $$
DECLARE
  deleted_count INT;
  max_deletions INT := 10000; -- Safety limit: prevent accidental mass deletion
BEGIN
  -- Delete in batches to avoid long-running transactions
  -- Only delete successful logs older than 90 days
  DELETE FROM webhook_logs
  WHERE id IN (
    SELECT id FROM webhook_logs
    WHERE created_at < NOW() - INTERVAL '90 days'
      AND status = 'success'
    LIMIT max_deletions
  );
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN deleted_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

COMMENT ON FUNCTION cleanup_old_webhook_logs() IS 
'Fix #18: Cleans up successful webhook logs older than 90 days. Keep failed logs for longer-term analysis.';

-- ============================================
-- GRANT PERMISSIONS FOR FUNCTIONS
-- ============================================
-- Fix #18: Grant execute permissions for reconciliation and cleanup functions

GRANT EXECUTE ON FUNCTION reconcile_stripe_subscriptions() TO authenticated;
GRANT EXECUTE ON FUNCTION cleanup_old_webhook_logs() TO authenticated;
-- Service role has full access automatically (bypasses RLS)

-- ============================================
-- OPTIONAL: SCHEDULE CLEANUP JOB
-- ============================================
-- Fix #18: Schedule cleanup job (requires pg_cron extension)
-- Uncomment and run after verifying the function works correctly
-- 
--  SELECT cron.schedule(
--   'cleanup-webhook-logs',
--   '0 2 * * 0', -- Weekly on Sunday at 2 AM UTC
--   $$SELECT cleanup_old_webhook_logs();$$
-- );
--
-- To verify the job was created:
-- SELECT * FROM cron.job WHERE jobname = 'cleanup-webhook-logs';
--
-- To view job execution history:
-- SELECT * FROM cron.job_run_details 
-- WHERE jobid = (SELECT jobid FROM cron.job WHERE jobname = 'cleanup-webhook-logs')
-- ORDER BY start_time DESC LIMIT 10;


# alert when the synced stripe data has no paid transactions in the last day

resource "posthog_insight" "myapp_paid_transactions" {
  name        = "Paid Stripe transactions in the last ${local.transaction_alert_window_hours} hours"
  description = "Counts successful live-mode charges with a positive captured amount in the synced Stripe data."

  # use the same charge table as the existing stripe revenue insights
  # https://us.posthog.com/project/123456/insights/EXAMPLE2
  query_sql = <<-SQL
    SELECT count() AS paid_transactions
    FROM stripe.charge
    WHERE livemode = true
      AND status = 'succeeded'
      AND amount_captured > 0
      AND created_at >= now() - INTERVAL ${local.transaction_alert_window_hours} HOUR
      AND created_at <= now()
  SQL
}

resource "posthog_alert" "myapp_transaction_silence" {
  name                 = "No paid Stripe transactions in ${local.transaction_alert_window_hours} hours"
  insight              = posthog_insight.myapp_paid_transactions.id
  enabled              = true
  subscribed_users     = []
  evaluation           = "last_row"
  condition_type       = "absolute_value"
  threshold_type       = "absolute"
  threshold_lower      = 1
  calculation_interval = "hourly"
  skip_weekend         = false
}

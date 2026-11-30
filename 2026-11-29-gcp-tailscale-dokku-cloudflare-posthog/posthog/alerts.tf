# manage the existing myapp insight alert rules
resource "posthog_alert" "myapp_insight" {
  for_each = {
    rage_click_rate = {
      name = "Rage click rate above 10% on a page with 20+ visitors"
      # https://us.posthog.com/project/123456/insights/EXAMPLE1
      insight_id = 10000001
      # the SQL insight filters yesterday's pages to those with at least 20 visitors
      upper        = 0.1
      evaluation   = "any_row"
      column       = "rage_click_rate"
      label_column = "page"
    }
    daily_active_users = {
      name       = "Daily active users below ${local.activity_baseline_floor * 100}% of weekly baseline for two days"
      insight_id = posthog_insight.myapp_activity_baseline.id
      # the SQL insight signals once when a dip reaches its second consecutive day
      upper        = 0
      evaluation   = "last_row"
      column       = "alert_signal"
      label_column = null
    }
  }

  name                 = each.value.name
  insight              = each.value.insight_id
  enabled              = true
  condition_type       = "absolute_value"
  threshold_type       = "absolute"
  threshold_upper      = each.value.upper
  calculation_interval = "daily"
  skip_weekend         = false
  evaluation           = each.value.evaluation
  column               = each.value.column
  label_column         = each.value.label_column

  # both alerts notify the same existing posthog subscriber
  subscribed_users = [100001]
}

# share PostHog alert thresholds and the Slack destination used by log and insight alerts
locals {
  # alert when the seven-day DAU average stays below 70% of the recent baseline
  activity_baseline_floor = 0.7
  # evaluate silence over a half hour of logs and a full day of Stripe transactions
  log_silence_window_minutes     = 30
  transaction_alert_window_hours = 24

  slack_alert_inputs       = jsondecode(file("${path.module}/slack-alert-inputs.json"))
  slack_alert_channel_name = "#ops-alerts"
}

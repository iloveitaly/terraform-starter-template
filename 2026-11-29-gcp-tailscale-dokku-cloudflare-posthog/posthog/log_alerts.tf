# detect when the production posthog project stops receiving logs

resource "posthog_logs_alert" "myapp_log_silence" {
  name    = "No logs received in ${local.log_silence_window_minutes} minutes"
  enabled = true
  # fire after one complete window with zero logs: https://posthog.com/docs/logs/alerts
  threshold_count     = 1
  threshold_operator  = "below"
  window_minutes      = local.log_silence_window_minutes
  evaluation_periods  = 1
  datapoints_to_alarm = 1

  # posthog requires a filter, and matching every message includes all services and severities
  # https://posthog.com/docs/logs/alerts#configure-filters
  filter_group_json = jsonencode({
    type = "AND"
    values = [{
      type = "AND"
      values = [{
        type     = "log"
        key      = "message"
        operator = "regex"
        value    = ".*"
      }]
    }]
  })
}

resource "posthog_logs_alert_destination" "myapp_log_silence_slack" {
  alert_id           = posthog_logs_alert.myapp_log_silence.id
  type               = "slack"
  slack_workspace_id = local.slack_alert_inputs.slack_workspace.value
  slack_channel_id   = local.slack_alert_inputs.channel.value
  slack_channel_name = local.slack_alert_channel_name
}

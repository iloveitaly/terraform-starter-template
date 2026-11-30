# manage slack delivery functions attached to the insight alerts

resource "posthog_hog_function" "myapp_alert_slack" {
  for_each = merge(posthog_alert.myapp_insight, {
    transaction_silence = posthog_alert.myapp_transaction_silence
  })

  name        = "${each.value.name}: Slack ${local.slack_alert_channel_name}"
  description = "Sends a message to a Slack channel"
  type        = "internal_destination"
  enabled     = true
  template_id = "template-slack"
  inputs_json = jsonencode(local.slack_alert_inputs)

  filters_json = jsonencode({
    source = "internal-events"
    # the provider retains the server's bytecode contract when importing filters
    bytecode_contract = "3e27c521a9196793"
    events = [{
      id   = "$insight_alert_firing"
      type = "events"
    }]
    properties = [{
      key      = "alert_id"
      type     = "event"
      value    = each.value.id
      operator = "exact"
    }]
  })
}

# chart the seven-day daily active user average against its recent baseline

resource "posthog_insight" "myapp_activity_baseline" {
  name        = "Daily active users vs. weekly baseline"
  description = "Compares the average DAU over seven completed days with the median of the prior four weekly averages."

  query_json = jsonencode({
    kind    = "DataVisualizationNode"
    display = "ActionsLineGraph"
    source = {
      kind = "HogQLQuery"
      query = templatefile("${path.module}/daily_activity.sql.tftpl", {
        baseline_floor = local.activity_baseline_floor
      })
      filters = { filterTestAccounts = true }
    }
    chartSettings = {
      xAxis = { column = "day" }
      yAxis = [
        { column = "average_dau" },
        { column = "baseline_dau" },
      ]
      showLegend = true
    }
  })
}

resource "azurerm_monitor_diagnostic_setting" "blob" {
  count = var.create_diagnostic_setting ? 1 : 0

  name                       = var.diagnostic_setting_name
  target_resource_id         = "${var.storage_account_id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "StorageWrite"
  }

  # azurerm 3.x plans to remove the disabled metric blocks Azure returns on every run.
  lifecycle {
    ignore_changes = [metric]
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  description         = local.description
  enabled             = var.alert_enabled
  severity            = var.severity
  scopes              = [var.log_analytics_workspace_id]

  evaluation_frequency    = var.evaluation_frequency
  window_duration         = "P2D"
  auto_mitigation_enabled = true

  # StorageBlobLogs doesn't exist in a workspace until the first log arrives.
  skip_query_validation = true

  criteria {
    query                   = local.query
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0

    dimension {
      name     = "Source"
      operator = "Include"
      values   = ["*"]
    }
  }

  action {
    action_groups = var.action_group_ids
  }

  tags = var.tags

  depends_on = [azurerm_monitor_diagnostic_setting.blob]
}

output "alert_id" {
  description = "ID of the alert rule."
  value       = azurerm_monitor_scheduled_query_rules_alert_v2.this.id
}

output "diagnostic_setting_id" {
  description = "ID of the diagnostic setting, or null when create_diagnostic_setting is false."
  value       = try(azurerm_monitor_diagnostic_setting.blob[0].id, null)
}

output "query" {
  description = "The rendered KQL query, for running by hand in the workspace."
  value       = local.query
}

output "storage_account_name" {
  value = azurerm_storage_account.test.name
}

output "storage_account_key" {
  value     = azurerm_storage_account.test.primary_access_key
  sensitive = true
}

output "workspace_customer_id" {
  value = azurerm_log_analytics_workspace.test.workspace_id
}

output "alert_id" {
  value = module.storage_freshness.alert_id
}

output "diagnostic_setting_id" {
  value = module.storage_freshness.diagnostic_setting_id
}

output "query" {
  value = module.storage_freshness.query
}

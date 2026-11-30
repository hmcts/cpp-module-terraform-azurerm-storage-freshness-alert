mock_provider "azurerm" {}

variables {
  name                       = "sa-freshness"
  resource_group_name        = "rg-alerts"
  storage_account_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-data/providers/Microsoft.Storage/storageAccounts/sabackups01"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-logs/providers/Microsoft.OperationalInsights/workspaces/law"
  action_group_ids           = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-alerts/providers/Microsoft.Insights/actionGroups/ag"]
  sources = {
    imz = { path_prefix = "ngf-imz/MPDIMZBNGF/snapshots/" }
    dmz = { path_prefix = "ngf-dmz/MPDDMZBNGF/snapshots/", max_age_hours = 26 }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.blob) == 1
    error_message = "Expected the diagnostic setting by default."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.blob[0].target_resource_id == "${var.storage_account_id}/blobServices/default"
    error_message = "Diagnostic setting must target the blob service."
  }

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this.window_duration == "P2D"
    error_message = "Window must be P2D."
  }

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this.enabled
    error_message = "Alert should be enabled by default."
  }

  assert {
    condition     = strcontains(output.query, "\"imz\", 48") && strcontains(output.query, "\"dmz\", 26")
    error_message = "Expected each source with its max age in the datatable."
  }

  assert {
    condition     = strcontains(output.query, "ObjectKey startswith_cs \"/sabackups01/ngf-imz/MPDIMZBNGF/snapshots/\", \"imz\"")
    error_message = "Expected prefix match on the full object key."
  }

  assert {
    condition     = strcontains(output.query, "where AccountName == \"sabackups01\"")
    error_message = "Expected the account filter."
  }

  assert {
    condition     = strcontains(output.query, "OperationName in (\"PutBlob\", \"PutBlockList\")")
    error_message = "Expected the default operations."
  }

  assert {
    condition     = strcontains(output.query, "union isfuzzy=true StorageBlobLogs, (datatable(")
    error_message = "Expected the fallback for a workspace without StorageBlobLogs."
  }
}

run "existing_diagnostic_setting_and_disabled_alert" {
  command = plan

  variables {
    create_diagnostic_setting = false
    alert_enabled             = false
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.blob) == 0
    error_message = "Expected no diagnostic setting."
  }

  assert {
    condition     = output.diagnostic_setting_id == null
    error_message = "Expected a null diagnostic_setting_id."
  }

  assert {
    condition     = !azurerm_monitor_scheduled_query_rules_alert_v2.this.enabled
    error_message = "Expected the alert to be disabled."
  }
}

run "rejects_max_age_over_48h" {
  command = plan

  variables {
    sources = { weekly = { path_prefix = "exports/", max_age_hours = 168 } }
  }

  expect_failures = [var.sources]
}

run "rejects_overlapping_prefixes" {
  command = plan

  variables {
    sources = {
      all = { path_prefix = "backups/" }
      one = { path_prefix = "backups/server01/" }
    }
  }

  expect_failures = [var.sources]
}

run "rejects_leading_slash" {
  command = plan

  variables {
    sources = { bad = { path_prefix = "/backups/" } }
  }

  expect_failures = [var.sources]
}

run "rejects_line_break_in_prefix" {
  command = plan

  variables {
    sources = { bad = { path_prefix = "backups/\nx/" } }
  }

  expect_failures = [var.sources]
}

run "rejects_daily_evaluation" {
  command = plan

  variables {
    evaluation_frequency = "P1D"
  }

  expect_failures = [var.evaluation_frequency]
}

run "rejects_bad_source_name" {
  command = plan

  variables {
    sources = { "has space" = { path_prefix = "backups/" } }
  }

  expect_failures = [var.sources]
}

run "rejects_non_storage_id" {
  command = plan

  variables {
    storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv"
  }

  expect_failures = [var.storage_account_id]
}

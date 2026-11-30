module "tag_set" {
  source         = "git::https://github.com/hmcts/cpp-module-terraform-azurerm-tag-generator.git?ref=main"
  namespace      = var.namespace
  application    = var.application
  costcode       = var.costcode
  owner          = var.owner
  version_number = var.version_number
  attribute      = var.attribute
  environment    = var.environment
  type           = var.type
}

locals {
  # Tag names are case-insensitive in Azure, so extra tags replace generated ones whatever their case.
  extra_tag_names = [for name in keys(var.extra_tags) : lower(name)]
  tags = merge(
    { for name, value in module.tag_set.tags : name => value if !contains(local.extra_tag_names, lower(name)) },
    var.extra_tags,
  )
}

resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
}

resource "azurerm_resource_group" "test" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_log_analytics_workspace" "test" {
  name                = "law-lab-cpp-freshness-${random_string.suffix.result}"
  location            = azurerm_resource_group.test.location
  resource_group_name = azurerm_resource_group.test.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_storage_account" "test" {
  name                     = "salabfresh${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.test.name
  location                 = azurerm_resource_group.test.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = local.tags
}

resource "azurerm_storage_container" "backups" {
  name                  = "backups"
  storage_account_id    = azurerm_storage_account.test.id
  container_access_type = "private"
}

resource "azurerm_monitor_action_group" "test" {
  name                = "ag-lab-cpp-freshness"
  resource_group_name = azurerm_resource_group.test.name
  short_name          = "freshtest"
  tags                = local.tags
}

module "storage_freshness" {
  source = "../"

  name                       = "storage-freshness-${azurerm_storage_account.test.name}"
  resource_group_name        = azurerm_resource_group.test.name
  location                   = var.location
  storage_account_id         = azurerm_storage_account.test.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.test.id
  action_group_ids           = [azurerm_monitor_action_group.test.id]
  alert_enabled              = false
  tags                       = local.tags

  sources = {
    fresh = { path_prefix = "backups/fresh/" }
    stale = { path_prefix = "backups/stale/", max_age_hours = 1 }
  }
}

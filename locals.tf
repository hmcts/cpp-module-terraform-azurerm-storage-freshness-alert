locals {
  storage_account_name = lower(regex("(?i)/storageAccounts/([^/]+)$", var.storage_account_id)[0])

  query = templatefile("${path.module}/templates/freshness.kql.tftpl", {
    account    = local.storage_account_name
    sources    = var.sources
    operations = var.operations
  })

  description = coalesce(
    var.description,
    format(
      "No successful write to %s within the expected time for: %s.",
      local.storage_account_name,
      join(", ", [for name, source in var.sources : "${name} (${source.path_prefix}, ${source.max_age_hours}h)"])
    )
  )
}

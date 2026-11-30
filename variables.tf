variable "name" {
  description = "Name of the alert rule."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the alert rule."
  type        = string
}

variable "location" {
  description = "Location of the alert rule."
  type        = string
  default     = "uksouth"
}

variable "storage_account_id" {
  description = "ID of the storage account to watch."
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Storage/storageAccounts/[a-z0-9]{3,24}$", var.storage_account_id))
    error_message = "storage_account_id must be a storage account resource ID."
  }
}

variable "log_analytics_workspace_id" {
  description = "Log Analytics workspace that receives the blob logs and that the alert queries."
  type        = string
}

variable "action_group_ids" {
  description = "Action groups to notify."
  type        = list(string)

  validation {
    condition     = length(var.action_group_ids) > 0
    error_message = "Set at least one action group."
  }
}

variable "sources" {
  description = <<-EOT
    Paths where data is expected, keyed by a short name that appears in the alert.
    path_prefix starts with the container name, e.g. "backups/server01/". Only writes under it count.
    max_age_hours is how long the path can go without a successful write before the alert fires (1 to 48).
  EOT
  type = map(object({
    path_prefix   = string
    max_age_hours = optional(number, 48)
  }))

  validation {
    condition     = length(var.sources) > 0
    error_message = "Set at least one source."
  }

  validation {
    condition     = alltrue([for name in keys(var.sources) : can(regex("^[A-Za-z0-9._-]{1,64}$", name))])
    error_message = "Source names may only contain letters, digits, '.', '_' and '-' (up to 64 characters)."
  }

  validation {
    condition     = alltrue([for source in values(var.sources) : can(regex("^[$a-z0-9][a-z0-9-]{2,62}/[^\"\\\\\n\r]*$", source.path_prefix))])
    error_message = "path_prefix must start with a container name and '/', with no leading '/', quotes, backslashes or line breaks."
  }

  validation {
    condition     = alltrue([for source in values(var.sources) : source.max_age_hours >= 1 && source.max_age_hours <= 48 && floor(source.max_age_hours) == source.max_age_hours])
    error_message = "max_age_hours must be a whole number from 1 to 48 (log search alerts look back at most 2 days)."
  }

  validation {
    condition = alltrue(flatten([
      for a, source_a in var.sources : [
        for b, source_b in var.sources : a == b || !startswith(source_a.path_prefix, source_b.path_prefix)
      ]
    ]))
    error_message = "Source path prefixes must not overlap."
  }
}

variable "operations" {
  description = "Blob log operations that count as a write. Accounts written through the Data Lake (DFS) endpoint may log other operation names."
  type        = list(string)
  default     = ["PutBlob", "PutBlockList"]

  validation {
    condition     = length(var.operations) > 0 && alltrue([for operation in var.operations : can(regex("^[A-Za-z]+$", operation))])
    error_message = "operations must be a non-empty list of operation names."
  }
}

variable "create_diagnostic_setting" {
  description = "Send the account's blob StorageWrite logs to the workspace. Set to false if another diagnostic setting already does."
  type        = bool
  default     = true
}

variable "diagnostic_setting_name" {
  description = "Name of the diagnostic setting on the blob service."
  type        = string
  default     = "storage-freshness"
}

variable "alert_enabled" {
  description = "Whether the alert rule is enabled. Logs only start when the diagnostic setting is created, so deploy with false and enable once the first write is logged."
  type        = bool
  default     = true
}

variable "severity" {
  description = "Alert severity, 0 (critical) to 4 (verbose)."
  type        = number
  default     = 2

  validation {
    condition     = contains([0, 1, 2, 3, 4], var.severity)
    error_message = "severity must be 0, 1, 2, 3 or 4."
  }
}

variable "evaluation_frequency" {
  description = "How often the alert runs."
  type        = string
  default     = "PT1H"

  validation {
    condition     = contains(["PT15M", "PT30M", "PT1H", "PT2H", "PT3H", "PT6H"], var.evaluation_frequency)
    error_message = "evaluation_frequency must be one of PT15M, PT30M, PT1H, PT2H, PT3H or PT6H."
  }
}

variable "description" {
  description = "Alert description. Defaults to one built from the account and sources."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for the alert rule."
  type        = map(string)
  default     = {}
}

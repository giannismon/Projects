variable "location" {
  description = "Azure region of the state storage."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that holds only the state storage accounts."
  type        = string
}

variable "tags" {
  description = "Tags applied to the resource group and every storage account."
  type        = map(string)
  default     = {}
}

variable "admin_groups" {
  description = <<-EOT
    Entra groups that get read/write on the state of EVERY environment
    (the platform team), keyed by a logical name. object_id = the group's
    Object ID. People get access by joining the group, never one by one.
  EOT
  type = map(object({
    object_id = string
  }))
  default = {}

  validation {
    condition     = alltrue([for g in var.admin_groups : can(regex("^[0-9a-fA-F-]{36}$", g.object_id))])
    error_message = "admin_groups: object_id must be the group's Object ID (a GUID). Replace the <...> placeholder in terraform.tfvars."
  }
}

variable "grant_deployer_access" {
  description = "Lab shortcut: give whoever runs this read/write on every environment. Leave false in production and use admin_groups."
  type        = bool
  default     = false
}

variable "environments" {
  description = <<-EOT
    One state storage account per environment, keyed by environment name.
    storage_account_name: globally unique, 3-24 lowercase letters and digits.
    replication_type:     LRS, ZRS, GRS, RAGRS, GZRS or RAGZRS.
    retention_days:       how long a deleted state file can be restored.
    access:               extra identities for THIS environment only, keyed by
                          a logical name: the environment's pipeline service
                          principal, a read-only auditors group, ...
                          role defaults to read/write.
  EOT
  type = map(object({
    storage_account_name = string
    replication_type     = optional(string, "GRS")
    retention_days       = optional(number, 30)
    access = optional(map(object({
      object_id = string
      role      = optional(string, "Storage Blob Data Contributor")
    })), {})
  }))

  validation {
    condition     = length(var.environments) > 0
    error_message = "Define at least one environment."
  }

  validation {
    condition     = alltrue([for e in var.environments : can(regex("^[a-z0-9]{3,24}$", e.storage_account_name))])
    error_message = "storage_account_name must be 3-24 lowercase letters and digits."
  }

  validation {
    condition     = alltrue([for e in var.environments : contains(["LRS", "ZRS", "GRS", "RAGRS", "GZRS", "RAGZRS"], e.replication_type)])
    error_message = "replication_type must be LRS, ZRS, GRS, RAGRS, GZRS or RAGZRS."
  }

  validation {
    condition     = alltrue([for e in var.environments : e.retention_days >= 1 && e.retention_days <= 365])
    error_message = "retention_days must be between 1 and 365."
  }

  validation {
    condition = alltrue(flatten([
      for e in var.environments : [
        for a in e.access : can(regex("^[0-9a-fA-F-]{36}$", a.object_id))
      ]
    ]))
    error_message = "access: object_id must be an Object ID (a GUID). Replace any <...> placeholder in terraform.tfvars."
  }

  validation {
    condition = alltrue(flatten([
      for e in var.environments : [
        for a in e.access : contains(["Storage Blob Data Contributor", "Storage Blob Data Reader"], a.role)
      ]
    ]))
    error_message = "access role must be Storage Blob Data Contributor (read/write) or Storage Blob Data Reader (read only)."
  }
}

variable "location" {
  description = "Azure region of the state storage."
  type        = string
  default     = "West Europe"
}

variable "resource_group_name" {
  description = "Resource group that holds only the state storage account."
  type        = string
  default     = "rg-tfstate"
}

variable "storage_account_name" {
  description = "Storage account for the state files. Globally unique, 3-24 lowercase letters and digits."
  type        = string
  default     = "sttfstatemonastiridis"

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "storage_account_name must be 3-24 lowercase letters and digits."
  }
}

variable "environments" {
  description = "One state container per environment, named tfstate-<environment>."
  type        = list(string)
  default     = ["qa", "prod"]
}

variable "tags" {
  description = "Tags applied to the resource group and the storage account."
  type        = map(string)
  default = {
    purpose    = "terraform-state"
    managed_by = "terraform"
  }
}

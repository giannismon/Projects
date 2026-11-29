variable "location" {
  description = "Azure region of the state storage."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that holds the state storage accounts."
  type        = string
}

variable "admin_group_name" {
  description = "Entra group whose members may read/write the state. Created by this folder, with you as a member."
  type        = string
}

variable "environments" {
  description = "One state storage account per environment."
  type = map(object({
    storage_account_name = string # globally unique, 3-24 lowercase letters and digits
    replication_type     = string # LRS (one region) or GRS (copy in a second region)
    retention_days       = number # how long a deleted state file can be restored
  }))
}

variable "tags" {
  description = "Tags for every resource."
  type        = map(string)
  default     = {}
}

variable "vms" {
  description = <<-EOT
    VMs to create. The key is a stable logical name (prod, web1, app) that
    drives the Azure names (vm-monastiridis-<key>, nic-monastiridis-<key>) and
    is the resource identity in state, so renaming a key destroys and recreates
    the VM. private_ip = null means Dynamic allocation.
  EOT
  type = map(object({
    private_ip   = optional(string)
    vm_size      = optional(string, "Standard_B1s")
    os_disk_type = optional(string, "Standard_LRS")
    zone         = optional(string)
    image = optional(object({
      publisher = string
      offer     = string
      sku       = string
      version   = optional(string, "latest")
      }), {
      publisher = "Canonical"
      offer     = "0001-com-ubuntu-server-jammy"
      sku       = "22_04-lts"
      version   = "latest"
    })
  }))

  validation {
    condition     = length(distinct([for v in var.vms : v.private_ip if v.private_ip != null])) == length([for v in var.vms : v.private_ip if v.private_ip != null])
    error_message = "Two VMs cannot share the same private_ip."
  }
}

variable "subnet_id" {
  description = "Subnet that holds the NICs of every VM."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the VMs."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "admin_username" {
  description = "Local admin username, shared by every VM."
  type        = string
}

variable "admin_ssh_public_key" {
  description = <<-EOT
    PUBLIC SSH key of the local admin. Break-glass only: day-to-day logins go
    through Entra ID. A public key is safe to keep in git; the private key never
    leaves your machine.
  EOT
  type        = string

  validation {
    condition     = startswith(trimspace(var.admin_ssh_public_key), "ssh-")
    error_message = "admin_ssh_public_key must be a PUBLIC key (ssh-rsa AAAA...), never the private key."
  }
}

variable "entra_logins" {
  description = <<-EOT
    Entra groups that may log in, keyed by a logical name. People get access
    by joining the group, never one by one.
    object_id = the group's Object ID in Entra ID.
    admin = true gives sudo (Virtual Machine Administrator Login),
    false gives a normal user (Virtual Machine User Login).
  EOT
  type = map(object({
    object_id = string
    admin     = optional(bool, false)
  }))
  default = {}

  validation {
    condition     = alltrue([for l in var.entra_logins : can(regex("^[0-9a-fA-F-]{36}$", l.object_id))])
    error_message = "entra_logins: object_id must be the group's Object ID (a GUID). Replace the <...> placeholder."
  }
}

variable "grant_deployer_login" {
  description = "Lab shortcut: let whoever runs Terraform log in as admin. Leave false in production (the deployer is a pipeline) and use entra_logins."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to the VMs and their NICs."
  type        = map(string)
  default     = {}
}

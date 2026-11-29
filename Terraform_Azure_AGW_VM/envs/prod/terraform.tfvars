################################## Resource Group ##################################
rg_name  = "rg-prod"
location = "West Europe"

################################## Key Vault ##################################
kv_name = "kv-prod"

################################## Networking ##################################
address_space = ["10.0.0.0/16"]

subnets = {
  vm = {
    address_prefix = "10.0.1.0/24"
  }
  agw = {
    address_prefix = "10.0.2.0/24"
  }
  bastion = {
    address_prefix = "10.0.3.0/24"
    name           = "AzureBastionSubnet"
  }
}

################################## Virtual Machines ##################################
admin_username = "azureuser"

# No password anywhere. People log in with Entra ID.
# Production: through GROUPS (Object ID: Entra ID > Groups > the group),
#             and grant_deployer_login = false.
# Lab:        grant_deployer_login = true lets whoever runs terraform log in as admin.
grant_deployer_login = true

entra_logins = {
  # vm-admins = {
  #   object_id = "00000000-0000-0000-0000-000000000000" # sg-vm-admins-prod
  #   admin     = true # sudo
  # }
  # vm-users = {
  #   object_id = "00000000-0000-0000-0000-000000000000" # sg-vm-users-prod
  # }
}

# Break-glass only: the PUBLIC key of the local admin (default ~/.ssh/id_rsa.pub).
# admin_ssh_public_key_path = "~/.ssh/id_rsa.pub"

vms = {
  prod = {
    private_ip   = "10.0.1.10"
    vm_size      = "Standard_D2s_v3"
    os_disk_type = "Standard_LRS"
  }
  # app2 = {
  #   private_ip = "10.0.1.11"
  #   vm_size    = "Standard_D2s_v3"
  # }
}

################################## Data Disks ##################################
disks = {
  disk1 = {
    vm           = "prod"
    disk_size_gb = 100
    disk_type    = "Premium_LRS"
    lun          = 0
  }
  disk2 = {
    vm           = "prod"
    disk_size_gb = 50
    disk_type    = "Premium_LRS"
    lun          = 1
  }
  # disk3 = {
  #   vm           = "app2"
  #   disk_size_gb = 256
  #   disk_type    = "Premium_LRS"
  #   lun          = 0
  #   caching      = "ReadOnly"
  # }
}

################################## Tags ##################################
tags = {
  environment = "prod"
  managed_by  = "terraform"
}

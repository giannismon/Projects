include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../../modules/agw"
}

dependency "networking" {
  config_path = "../networking"
}

dependency "identity" {
  config_path = "../identity"
}

dependency "keyvault" {
  config_path = "../keyvault"
}

dependency "vms" {
  config_path = "../vms"
}

inputs = {
  agw_name      = "main"
  agw_subnet_id = dependency.networking.outputs.subnet_ids["agw"]
  identity_id   = dependency.identity.outputs.id

  backend_pools = {
    "agw-backend-pool" = {
      ip_addresses = values(dependency.vms.outputs.private_ips) # every VM in env.hcl
    }
  }

  ssl_certificates = {
    "agw-ssl-cert" = {
      key_vault_secret_id = dependency.keyvault.outputs.certificate_secret_ids["agw-ssl-cert"]
    }
  }
}

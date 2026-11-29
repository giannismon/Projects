include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "../../../modules/vm"
}

dependency "networking" {
  config_path = "../networking"
}

dependency "keyvault" {
  config_path = "../keyvault"
}

inputs = {
  vms            = local.env.vms # one VM per entry in env.hcl
  subnet_id      = dependency.networking.outputs.subnet_ids["vm"]
  admin_username = local.env.admin_username
  admin_password = dependency.keyvault.outputs.secret_values["vm-admin-password"]
}

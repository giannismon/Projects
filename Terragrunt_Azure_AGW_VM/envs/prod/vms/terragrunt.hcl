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

inputs = {
  vms            = local.env.vms # one VM per entry in env.hcl
  subnet_id      = dependency.networking.outputs.subnet_ids["vm"]
  admin_username = local.env.admin_username

  # No password: people log in with Entra ID, the SSH key is break-glass only.
  admin_ssh_public_key = file(pathexpand(local.env.admin_ssh_public_key_path))
  entra_logins         = local.env.entra_logins
  grant_deployer_login = local.env.grant_deployer_login
}

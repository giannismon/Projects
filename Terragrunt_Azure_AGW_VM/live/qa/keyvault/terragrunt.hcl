include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "../../../modules/keyvault"
}

dependency "identity" {
  config_path = "../identity"
}

inputs = {
  kv_name = local.env.kv_name

  secrets = {
    # Read from the environment, never from git. Fails fast if it is not set.
    "vm-admin-password" = {
      value = get_env("VM_ADMIN_PASSWORD")
    }
  }

  certificates = {
    "agw-ssl-cert" = {
      subject = "CN=agw-monastiridis"
    }
  }

  access_policies = {
    agw = {
      object_id               = dependency.identity.outputs.principal_id
      secret_permissions      = ["Get"]
      certificate_permissions = ["Get"]
    }
  }
}

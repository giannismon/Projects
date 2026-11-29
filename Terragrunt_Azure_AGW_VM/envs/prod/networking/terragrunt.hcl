include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "../../../modules/networking"
}

# Only ordering: the resource group must exist first.
dependencies {
  paths = ["../rg"]
}

inputs = {
  address_space = local.env.address_space
  subnets       = local.env.subnets
}

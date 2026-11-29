include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "../../../modules/disk"
}

dependency "vms" {
  config_path = "../vms"
}

inputs = {
  disks  = local.env.disks # one disk per entry in env.hcl
  vm_ids = dependency.vms.outputs.vm_ids
}

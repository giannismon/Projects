include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../../modules/bastion"
}

dependency "networking" {
  config_path = "../networking"
}

inputs = {
  bastion_subnet_id = dependency.networking.outputs.subnet_ids["bastion"]
}

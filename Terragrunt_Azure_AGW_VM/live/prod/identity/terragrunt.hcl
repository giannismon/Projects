include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../../modules/identity"
}

# Only ordering: the resource group must exist first.
dependencies {
  paths = ["../rg"]
}

inputs = {
  name = "id-agw"
}

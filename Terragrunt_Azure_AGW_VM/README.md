# Terragrunt Azure AGW + VM

The same infrastructure as [Terraform_Azure_AGW_VM](../Terraform_Azure_AGW_VM), built with Terragrunt: an Application Gateway (WAF_v2) with an HTTP → HTTPS redirect, a self-signed certificate in Key Vault, Linux VMs with data disks, and Azure Bastion, for **QA** and **PROD**.

The modules are exact copies of the Terraform ones. The only addition is `identity`, because Terragrunt units can only call modules. VMs and disks are maps, so you add a VM by adding data. You never add a unit or a module for it.

## Layout

```
Terragrunt_Azure_AGW_VM/
├── root.hcl                  # provider + inputs every unit gets (rg name, location, tags)
├── live/
│   ├── qa/
│   │   ├── env.hcl           # ALL qa values: the equivalent of terraform.tfvars
│   │   ├── rg/               # one folder = one unit = one state
│   │   ├── identity/
│   │   ├── keyvault/
│   │   ├── networking/
│   │   ├── vms/
│   │   ├── disks/
│   │   ├── agw/
│   │   └── bastion/
│   └── prod/                 # same units, only env.hcl differs
└── modules/                  # rg, identity, keyvault, networking, vm, disk, agw, bastion
```

| Terraform project | Terragrunt project |
|---|---|
| `envs/qa/terraform.tfvars` | `live/qa/env.hcl` |
| `module "vms" { ... }` in `main.tf` | `live/qa/vms/terragrunt.hcl` |
| `module.networking.subnet_ids["vm"]` | `dependency.networking.outputs.subnet_ids["vm"]` |
| one state for the whole env | one state per unit |

## Dependency order

```
rg
├── identity ── keyvault ──┐
└── networking ────────────┴── vms ── disks
     ├── bastion
     └── agw   (also needs identity, keyvault and vms)
```

Terragrunt works out this order from the `dependency` / `dependencies` blocks.

## Add a second VM

In `live/qa/env.hcl` add an entry under `vms`, and its disks under `disks` if it needs any:

```hcl
vms = {
  qa   = { ... }                                              # existing
  app2 = { private_ip = "10.0.1.11", vm_size = "Standard_B1s" } # new
}

disks = {
  disk1 = { ... }                                    # existing
  disk2 = { ... }                                    # existing
  disk3 = { vm = "app2", disk_size_gb = 256, lun = 0 } # new
}
```

`vms` creates `vm-monastiridis-app2`, `disks` attaches `disk3` to it, and `agw` adds its IP to the backend pool. All three unit files stay as they are.

The map key (`qa`, `app2`, `disk1`) is the resource's identity in state. Renaming a key destroys the resource and creates it again, so a disk loses its data.

## Run it

Requires Terraform and Terragrunt (`choco install terragrunt`), and `az login`.

The VM password is never stored in git. Set it before **any** terragrunt command:

```bash
export VM_ADMIN_PASSWORD='<strong password>'        # Git Bash
$env:VM_ADMIN_PASSWORD = '<strong password>'        # PowerShell
```

```bash
cd live/qa
terragrunt hcl validate          # checks the HCL of every unit
terragrunt run --all apply       # every unit, in dependency order
terragrunt run --all plan        # once everything exists
```

One unit on its own:

```bash
cd live/qa/vms
terragrunt plan
terragrunt apply
```

## Things to know

- **`run --all` runs everything below the current folder.** From `live/` it would hit qa **and** prod. Always run it from inside `live/qa` or `live/prod`.
- **`run --all plan` on a fresh environment fails.** The units have no `mock_outputs`, so `plan` needs its dependencies to exist already. Use `run --all apply` for the first deploy.
- **State is local**: `terraform.tfstate` sits inside each unit's `.terragrunt-cache`, so deleting that folder loses the state. For anything real, add a `remote_state` block with an `azurerm` backend to `root.hcl`.

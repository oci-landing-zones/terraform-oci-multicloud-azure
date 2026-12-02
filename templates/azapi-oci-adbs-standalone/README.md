# Standalone Autonomous Database with AzAPI

Copy `main.tf` to an empty directory to provision an Oracle Database@Azure Autonomous Database, a resource group, and delegated VNet/subnet. It has no local module dependencies. The database uses the stable `2025-09-01` API; AzureRM manages only Azure networking and the group.

Use this template when you need an explicit BYOL database edition, storage in GB, AJD without character-set fields, or a long-term backup schedule. These properties are sent directly to the Oracle API rather than relying on pending AzureRM provider changes.

## Requirements and execution

- Terraform >= 1.9 and < 2.0; AzAPI 2.x and AzureRM 4.x.
- Complete Oracle Database@Azure onboarding, account linking, offer acceptance and consent. Register `Oracle.Database` and `Microsoft.Network` before deployment.
- Authenticate with Azure CLI or the providers' supported service-principal authentication. Your identity needs permission to create the group, network, subnet delegation, and Oracle database in a supported region.
- Select private IPv4 network ranges that do not overlap connected networks; the subnet must be inside the VNet and have sufficient free addresses.

```shell
az login --tenant <tenant-id>
az account set --subscription <subscription-id>
export TF_VAR_subscription_id='<subscription-id>'
export TF_VAR_location='<supported-region>'
# Supply TF_VAR_admin_password through a protected terminal or pipeline input.
terraform init
terraform plan -out=adbs.tfplan
terraform apply adbs.tfplan
```

Review capacity and licensing before applying: this creates paid database resources. State and saved plans contain the administrator password; store them privately. Use `terraform destroy` to remove resources created by this template.

## Input examples

The default is an OLTP database with 2 ECPUs, 1 TB, `LicenseIncluded`, and version `23ai`. Confirm version, workload, capacity and licensing availability in your target region. Set a unique `name_prefix` (1–14 letters/numbers, starting with a letter) to name the new database, group and network. `tags`, `vnet_address_space`, and `subnet_address_prefix` are also configurable. Outputs expose the group name, database ARM ID, OCI OCID, and lifecycle state.

Set values in a private `terraform.tfvars` file. Examples below are alternatives, not a combined configuration.

### GB storage

Exactly one storage unit must be configured. GB is an integer from 20–393216; TB is an integer from 1–384, subject to workload and service limits.

```hcl
data_storage_size_in_tbs = null
data_storage_size_in_gbs = 32
```

### BYOL Standard Edition

```hcl
license_model    = "BringYourOwnLicense"
database_edition = "StandardEdition"
```

`database_edition` accepts `StandardEdition` or `EnterpriseEdition`. Its default `null` omits `databaseEdition` so the service selects its default. Use an explicit edition with BYOL and verify your license entitlements.

### Autonomous JSON Database

```hcl
db_workload   = "AJD"
license_model = "LicenseIncluded"
```

AJD requires the default character-set input values; unsupported custom values fail planning. For AJD, both `characterSet` and `ncharacterSet` are omitted, including when the input variables contain their defaults. This avoids the invalid create payload described in [AzureRM PR #33792](https://github.com/hashicorp/terraform-provider-azurerm/pull/33792). Other workloads (`OLTP`, `DW`, `APEX`) send `character_set` (default `AL32UTF8`) and `national_character_set` (default `AL16UTF16`). These are create-time settings; changing them can require replacement.

### Long-term backup schedule

The API supports this property on update, so a separate `azapi_resource_action` sends an explicit PATCH and applies it after database creation.

```hcl
long_term_backup_schedule = {
  enabled                  = true
  repeat_cadence           = "Monthly"
  time_of_backup           = "2027-01-01T02:00:00Z"
  retention_period_in_days = 365
}
```

Cadence is `OneTime`, `Weekly`, `Monthly`, or `Yearly`; retention is 90–2558 days. To disable an existing schedule, set `long_term_backup_schedule = { enabled = false }` and apply. The PATCH sends only `isDisabled = true`. The action records the request without refreshing the schedule from GET, so missing disabled-schedule readback does not create a diff. To re-enable, supply the complete enabled object and apply.

This action does not detect external changes to the schedule. Input changes send another PATCH; to resend unchanged inputs deliberately, use `terraform apply -replace='azapi_resource_action.long_term_backup_schedule[0]'` and review the plan. The main database resource continues to manage its configured properties normally.

Setting the variable to `null` removes Terraform's action without sending a disable request. Disable and apply before setting it to null if the service schedule should stop. Deleting the action does not undo its changes; see the [provider documentation](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource_action).

For an existing AzureRM-managed database, see the [AzureRM workaround](../azurerm-oci-adbs-quickstart#disabling-long-term-backups). Do not manage one database with both standalone templates. This template is for a new deployment; migration requires deliberate state/import planning.

## Local validation

```shell
terraform fmt -check
terraform init -backend=false
terraform validate
terraform test
```

Tests use mock providers and plan only. They check request construction and input guards without Azure authentication or deployment; they do not prove service-side acceptance or convergence after a real PATCH.

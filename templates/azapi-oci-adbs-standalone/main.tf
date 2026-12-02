# Standalone Oracle Autonomous Database (ADBS) template using AzAPI.
# Share this file alone; it has no module or repository dependencies.
# Requires an onboarded Oracle Database@Azure subscription and permission to
# create resource groups, delegated networking, and Oracle databases.
# Register Oracle.Database and Microsoft.Network before deployment.
#
# Usage:
#   az login --tenant <azure-tenant-id>
#   az account set --subscription <azure-subscription-id>
#   terraform init
#   terraform plan -out=adbs.tfplan
#   terraform apply adbs.tfplan
# Supply subscription_id/location through a local tfvars file or TF_VAR_*.
# Supply TF_VAR_admin_password through protected terminal/pipeline inputs.
# Plans and state contain credentials: retain them privately; never publish them.
# Applying provisions paid database capacity. Review sizing and licensing first.

terraform {
  required_version = ">= 1.9, < 2.0"
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azapi" {
  subscription_id            = var.subscription_id
  skip_provider_registration = true
}

provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"
  features {}
}

variable "subscription_id" {
  description = "Onboarded Azure subscription ID; its service linkage selects the OCI tenancy."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be an Azure subscription UUID."
  }
}

variable "location" {
  description = "Azure region supporting Oracle Autonomous Database in this subscription."
  type        = string
  nullable    = false
}

variable "name_prefix" {
  description = "Unique database name and prefix for the new group and networking; 1-14 letters/numbers, starting with a letter."
  type        = string
  default     = "oradbadbs"
  nullable    = false
  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9]{0,13}$", var.name_prefix))
    error_message = "name_prefix must contain 1-14 letters/numbers and start with a letter."
  }
}

variable "admin_password" {
  description = "ADMIN password. Supply through protected inputs; never embed it in this shareable file."
  type        = string
  sensitive   = true
  nullable    = false
  validation {
    condition = (
      length(var.admin_password) >= 12 && length(var.admin_password) <= 30 &&
      can(regex("[A-Z]", var.admin_password)) &&
      can(regex("[a-z]", var.admin_password)) &&
      can(regex("[0-9]", var.admin_password)) &&
      !strcontains(lower(var.admin_password), "admin") &&
      !strcontains(var.admin_password, "\"")
    )
    error_message = "Use 12-30 characters including uppercase, lowercase and a digit, without double quotes or 'admin'."
  }
}

variable "db_version" {
  description = "An Autonomous Database version available in the target region; verify the service version metadata."
  type        = string
  default     = "23ai"
  nullable    = false
}

variable "compute_count" {
  description = "ECPUs allocated to this paid database."
  type        = number
  default     = 2
  nullable    = false
  validation {
    condition     = var.compute_count >= 2 && floor(var.compute_count) == var.compute_count
    error_message = "compute_count must be an integer of at least 2 ECPUs."
  }
}

# Customers can configure either dataStorageSizeInTbs or dataStorageSizeInGbs,
# but must supply exactly one. The default is 1 TB. Example tfvars choices:
#   data_storage_size_in_tbs = 1
# Or, to use GB instead (disable the default TB value):
#   data_storage_size_in_tbs = null
#   data_storage_size_in_gbs = 32
variable "data_storage_size_in_tbs" {
  description = "Allocated database storage in TB; set to null when using data_storage_size_in_gbs. Confirm service limits and pricing before applying."
  type        = number
  default     = 1
  validation {
    condition     = var.data_storage_size_in_tbs == null ? true : var.data_storage_size_in_tbs >= 1 && var.data_storage_size_in_tbs <= 384 && floor(var.data_storage_size_in_tbs) == var.data_storage_size_in_tbs
    error_message = "data_storage_size_in_tbs must be null or an integer from 1 through 384."
  }
}

variable "data_storage_size_in_gbs" {
  description = "Allocated database storage in GB; requires data_storage_size_in_tbs = null. Confirm service limits and pricing before applying."
  type        = number
  default     = null
  validation {
    condition     = var.data_storage_size_in_gbs == null ? true : var.data_storage_size_in_gbs >= 20 && var.data_storage_size_in_gbs <= 393216 && floor(var.data_storage_size_in_gbs) == var.data_storage_size_in_gbs
    error_message = "data_storage_size_in_gbs must be null or an integer from 20 through 393216."
  }
}

variable "db_workload" {
  description = "Autonomous Database workload: OLTP, DW, AJD, or APEX."
  type        = string
  default     = "OLTP"
  nullable    = false
  validation {
    condition     = contains(["OLTP", "DW", "AJD", "APEX"], var.db_workload)
    error_message = "db_workload must be OLTP, DW, AJD, or APEX."
  }
}

variable "database_edition" {
  description = "BYOL database edition; null omits databaseEdition and lets the service select its default."
  type        = string
  default     = null
  validation {
    condition     = var.database_edition == null ? true : contains(["StandardEdition", "EnterpriseEdition"], var.database_edition)
    error_message = "database_edition must be null, StandardEdition, or EnterpriseEdition."
  }
}

variable "character_set" {
  description = "Create-time database character set. AJD requires the default; omitted from its API payload."
  type        = string
  default     = "AL32UTF8"
  nullable    = false
}

variable "national_character_set" {
  description = "Create-time national character set. AJD requires the default; omitted from its API payload."
  type        = string
  default     = "AL16UTF16"
  nullable    = false
}

variable "license_model" {
  description = "LicenseIncluded or BringYourOwnLicense. AJD requires LicenseIncluded."
  type        = string
  default     = "LicenseIncluded"
  nullable    = false
  validation {
    condition     = contains(["LicenseIncluded", "BringYourOwnLicense"], var.license_model)
    error_message = "license_model must be LicenseIncluded or BringYourOwnLicense."
  }
}

variable "long_term_backup_schedule" {
  description = "Optional post-create backup schedule. Set enabled=false and apply to disable; null stops managing it without disabling the service schedule."
  type = object({
    enabled                  = optional(bool, true)
    repeat_cadence           = optional(string)
    time_of_backup           = optional(string)
    retention_period_in_days = optional(number)
  })
  default = null
  validation {
    condition = var.long_term_backup_schedule == null ? true : (
      !var.long_term_backup_schedule.enabled || (
        try(contains(["OneTime", "Weekly", "Monthly", "Yearly"], var.long_term_backup_schedule.repeat_cadence), false) &&
        can(formatdate("YYYY-MM-DD", var.long_term_backup_schedule.time_of_backup)) &&
        try(var.long_term_backup_schedule.retention_period_in_days >= 90 && var.long_term_backup_schedule.retention_period_in_days <= 2558 && floor(var.long_term_backup_schedule.retention_period_in_days) == var.long_term_backup_schedule.retention_period_in_days, false)
      )
    )
    error_message = "An enabled schedule requires a valid cadence, RFC3339 time_of_backup, and integer retention_period_in_days from 90 through 2558."
  }
}

variable "vnet_address_space" {
  description = "Private IPv4 VNet range; avoid overlap with connected networks."
  type        = string
  default     = "10.50.0.0/16"
  nullable    = false
  validation {
    condition     = can(cidrnetmask(var.vnet_address_space))
    error_message = "vnet_address_space must be an IPv4 CIDR."
  }
}

variable "subnet_address_prefix" {
  description = "Oracle-delegated subnet range inside the VNet."
  type        = string
  default     = "10.50.1.0/24"
  nullable    = false
  validation {
    condition     = can(cidrnetmask(var.subnet_address_prefix))
    error_message = "subnet_address_prefix must be an IPv4 CIDR."
  }
}

variable "tags" {
  description = "Tags for the new resources."
  type        = map(string)
  default     = {}
  nullable    = false
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.name_prefix}"
  location = var.location
  tags     = var.tags
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.name_prefix}"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.vnet_address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "oracle" {
  name                 = "snet-${var.name_prefix}"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [var.subnet_address_prefix]
  delegation {
    name = "oracle-database"
    service_delegation {
      name = "Oracle.Database/networkAttachments"
      actions = [
        "Microsoft.Network/networkinterfaces/*",
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

resource "azapi_resource" "adbs" {
  type      = "Oracle.Database/autonomousDatabases@2025-09-01"
  name      = var.name_prefix
  parent_id = azurerm_resource_group.this.id
  location  = var.location
  tags      = var.tags

  body = {
    properties = merge({
      dataBaseType                   = "Regular"
      dbWorkload                     = var.db_workload
      displayName                    = var.name_prefix
      adminPassword                  = var.admin_password
      dbVersion                      = var.db_version
      computeModel                   = "ECPU"
      computeCount                   = var.compute_count
      licenseModel                   = var.license_model
      isAutoScalingEnabled           = false
      isAutoScalingForStorageEnabled = false
      isMtlsConnectionRequired       = true
      vnetId                         = azurerm_virtual_network.this.id
      subnetId                       = azurerm_subnet.oracle.id
      }, var.data_storage_size_in_gbs != null ? {
      dataStorageSizeInGbs = var.data_storage_size_in_gbs
      } : {
      dataStorageSizeInTbs = var.data_storage_size_in_tbs
      }, var.database_edition == null ? {} : {
      databaseEdition = var.database_edition
      }, var.db_workload == "AJD" ? {} : {
      characterSet  = var.character_set
      ncharacterSet = var.national_character_set
    })
  }
  lifecycle {
    precondition {
      condition     = var.db_workload != "AJD" || (var.character_set == "AL32UTF8" && var.national_character_set == "AL16UTF16")
      error_message = "AJD requires the default AL32UTF8 and AL16UTF16 input values; both fields are omitted from the API request."
    }
    precondition {
      condition     = var.database_edition == null || var.license_model == "BringYourOwnLicense"
      error_message = "An explicit database_edition requires license_model = BringYourOwnLicense."
    }
    precondition {
      condition     = var.db_workload != "AJD" || var.license_model == "LicenseIncluded"
      error_message = "AJD requires license_model = LicenseIncluded."
    }
    precondition {
      condition     = (var.data_storage_size_in_tbs != null) != (var.data_storage_size_in_gbs != null)
      error_message = "Set exactly one of data_storage_size_in_tbs or data_storage_size_in_gbs. To use GB, set data_storage_size_in_tbs = null."
    }
  }
  response_export_values = ["properties.ocid", "properties.lifecycleState"]
  timeouts {
    create = "3h"
    update = "2h"
    delete = "1h"
  }
}

# The API exposes the schedule for updates only, so PATCH after creation.
resource "azapi_resource_action" "long_term_backup_schedule" {
  count       = var.long_term_backup_schedule == null ? 0 : 1
  type        = "Oracle.Database/autonomousDatabases@2025-09-01"
  resource_id = azapi_resource.adbs.id
  method      = "PATCH"
  when        = "apply"
  # This action sends schedule changes without reading a deleted schedule back.
  # It does not detect out-of-band schedule drift; see README for resending.
  body = {
    properties = {
      # Encode branches separately to preserve booleans/numbers and omit fields.
      longTermBackupSchedule = jsondecode(var.long_term_backup_schedule.enabled ? jsonencode({
        isDisabled            = false
        repeatCadence         = var.long_term_backup_schedule.repeat_cadence
        timeOfBackup          = var.long_term_backup_schedule.time_of_backup
        retentionPeriodInDays = var.long_term_backup_schedule.retention_period_in_days
      }) : jsonencode({ isDisabled = true }))
    }
  }
  timeouts {
    create = "2h"
    update = "2h"
    delete = "1h"
  }
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "autonomous_database_id" {
  value = azapi_resource.adbs.id
}

output "autonomous_database_ocid" {
  value = azapi_resource.adbs.output.properties.ocid
}

output "lifecycle_state" {
  value = azapi_resource.adbs.output.properties.lifecycleState
}

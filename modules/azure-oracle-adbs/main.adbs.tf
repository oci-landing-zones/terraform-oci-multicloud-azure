# Autonomous Database (Properties are read-only after creation)
resource "azapi_resource" "autonomous_db" {
  name                      = var.name
  type                      = "Oracle.Database/autonomousDatabases@2025-09-01"
  parent_id                 = data.azurerm_resource_group.resource_group.id
  location                  = var.location
  tags                      = var.tags
  schema_validation_enabled = false

  timeouts {
    create = "3h"
    update = "2h"
    delete = "1h"
  }

  body = {
    properties = merge({
      "adminPassword" : var.admin_password,
      "dataBaseType" : "Regular",
      "displayName" : var.display_name,
      "dbVersion" : var.db_version,
      "dbWorkload" : var.db_workload,
      "licenseModel" : var.license_model,
      "computeModel" : var.compute_model,

      # "cpuCoreCount" = var.cpu_core_count,
      "computeCount" : var.compute_count,

      "isAutoScalingEnabled" : var.auto_scaling_enabled,
      "isAutoScalingForStorageEnabled" : var.auto_scaling_for_storage_enabled,
      "isMtlsConnectionRequired" : var.mtls_connection_required

      "vnetId" : data.azurerm_virtual_network.virtual_network.id
      "subnetId" : data.azurerm_subnet.subnet.id
      "backupRetentionPeriodInDays" : var.backup_retention_period_in_days

      "openMode" : var.open_mode
      "permissionLevel" : var.permission_level
      "whitelistedIps" : var.whitelisted_ips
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
  response_export_values = ["id", "properties.ocid", "properties"]

  lifecycle {
    ignore_changes = all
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
}

# Wait until ADB become available state
resource "null_resource" "wait_until_available" {
  depends_on = [azapi_resource.autonomous_db]

  provisioner "local-exec" {
    command = <<-EOT
      az extension add --name oracle-database && az oracle-database autonomous-database wait --custom "lifecycleState=='Available'" --ids "${azapi_resource.autonomous_db.id}"
    EOT
  }
}

## Uncomment for updating properties using azapi_resource_action with PATCH
# resource "azapi_resource_action" "resource_allocation"{
#   depends_on = [ azapi_resource.autonomous_db, null_resource.wait_until_available ]
#   type                      = "Oracle.Database/autonomousDatabases@2025-09-01"
#   resource_id = azapi_resource.autonomous_db.id
#   method      = "PATCH"
#   body = {
#     "properties" : {
#       "backupRetentionPeriodInDays" : var.backup_retention_period_in_days
#       "computeCount" = var.compute_count
#       "dataStorageSizeInTbs" = var.data_storage_size_in_tbs
#       "isAutoScalingEnabled" = var.auto_scaling_enabled
#       "isAutoScalingForStorageEnabled" = var.auto_scaling_for_storage_enabled

#       ## Update is not supported from Azure at this time. Please use OCI Console / API.
#       # "customerContacts" = var.customer_contacts 
#       # "displayName" : var.display_name 
#       # "cpuCoreCount" = var.cpu_core_count 
#       # "adminPassword" = var.admin_password, 
#       # "licenseModel" = var.license_model, 
#       # "isMtlsConnectionRequired"= var.mtls_connection_required 
#       # "openMode" = var.open_mode 
#       # "permissionLevel" = var.permission_level

#       ## Non-updatable properties
#       # "dataBaseType" = "Regular",
#       # "dbVersion" = var.db_version,
#       # "dbWorkload" = var.db_workload,
#       # "computeModel" = var.compute_model,
#       # "characterSet" = var.character_set,
#       # "ncharacterSet" = var.national_character_set,
#       # "vnetId" = data.azurerm_virtual_network.virtual_network.id
#       # "subnetId" = data.azurerm_subnet.subnet.id
#     }
#   }
# }

## Uncomment for updating DR configurations
## (Seperate from other updates as cannot scale and update the database at the same time)
# resource "azapi_resource_action" "disaster_recovery"{
#   depends_on = [ azapi_resource_action.resource_allocation]
#   type                      = "Oracle.Database/autonomousDatabases@2025-09-01"
#   resource_id = azapi_resource.autonomous_db.id
#   method      = "PATCH"
#   body = {
#     "properties" : {
#       "isLocalDataGuardEnabled" = var.local_dataguard_enabled
#       "localAdgAutoFailoverMaxDataLossLimit" = var.local_adg_auto_failover_max_data_loss_limit
#     }
#   }
# }

## Uncomment for updating Azure Tags
## (Seperate from other updates as cannot have updates for both Autonomous Database properties and Tags in the same request)
# resource "azapi_resource_action" "tags"{
#   depends_on = [ azapi_resource_action.disaster_recovery ]
#   type                      = "Oracle.Database/autonomousDatabases@2025-09-01"
#   resource_id = azapi_resource.autonomous_db.id
#   method      = "PATCH"
#   body = {
#     "tags" : var.tags
#   }
# }

## WhitelistedIps cannot be updated in parallel with any of the following: 
## licenseModel, dbEdition, cpuCoreCount, computeCount, computeModel, adminPassword, isMTLSConnectionRequired, openMode, permissionLevel, dbWorkload, dbVersion, isRefreshable, dbName, scheduledOperations, dbToolsDetails, isLocalDataGuardEnabled, or isFreeTier.
# resource "azapi_resource_action" "whitelistedIps"{
#   depends_on  = [ azapi_resource.autonomous_db ]
#   type        = "Oracle.Database/autonomousDatabases@2025-09-01"
#   resource_id = azapi_resource.autonomous_db.id
#   method      = "PATCH"
#   body = {
#     "properties" : {
#       "whitelistedIps" = var.whitelisted_ips
#     }
#   }
# }
# The API exposes the schedule for updates only, so PATCH after creation.
resource "azapi_resource_action" "long_term_backup_schedule" {
  depends_on  = [null_resource.wait_until_available]
  count       = var.long_term_backup_schedule == null ? 0 : 1
  type        = "Oracle.Database/autonomousDatabases@2025-09-01"
  resource_id = azapi_resource.autonomous_db.id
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

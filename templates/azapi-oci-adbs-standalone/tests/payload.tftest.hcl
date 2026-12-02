mock_provider "azurerm" {}
mock_provider "azapi" {}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000001"
  location        = "eastus"
  admin_password  = "ExampleOnly12345"
}

run "default_tb" {
  command = plan
  assert {
    condition     = azapi_resource.adbs.body.properties.dataStorageSizeInTbs == 1 && !contains(keys(azapi_resource.adbs.body.properties), "dataStorageSizeInGbs")
    error_message = "Default request must send only TB storage."
  }
  assert {
    condition     = !contains(keys(azapi_resource.adbs.body.properties), "databaseEdition") && length(azapi_resource_action.long_term_backup_schedule) == 0
    error_message = "Optional edition and backup update must be absent by default."
  }
}

run "gb32_standard_byol" {
  command = plan
  variables {
    data_storage_size_in_tbs = null
    data_storage_size_in_gbs = 32
    database_edition         = "StandardEdition"
    license_model            = "BringYourOwnLicense"
  }
  assert {
    condition     = azapi_resource.adbs.body.properties.dataStorageSizeInGbs == 32 && !contains(keys(azapi_resource.adbs.body.properties), "dataStorageSizeInTbs") && azapi_resource.adbs.body.properties.databaseEdition == "StandardEdition"
    error_message = "GB32/BYOL Standard Edition must be forwarded without a TB property."
  }
}

run "ajd_omits_default_charsets" {
  command = plan
  variables { db_workload = "AJD" }
  assert {
    condition     = !contains(keys(azapi_resource.adbs.body.properties), "characterSet") && !contains(keys(azapi_resource.adbs.body.properties), "ncharacterSet") && azapi_resource.adbs.body.properties.dbWorkload == "AJD"
    error_message = "AJD must omit both default character sets."
  }
}

run "enabled_schedule" {
  command = plan
  variables {
    long_term_backup_schedule = {
      repeat_cadence           = "Monthly"
      time_of_backup           = "2027-01-01T02:00:00Z"
      retention_period_in_days = 365
    }
  }
  assert {
    condition     = !contains(keys(azapi_resource.adbs.body.properties), "longTermBackupSchedule") && azapi_resource_action.long_term_backup_schedule[0].body.properties.longTermBackupSchedule.isDisabled == false && azapi_resource_action.long_term_backup_schedule[0].body.properties.longTermBackupSchedule.retentionPeriodInDays == 365 && azapi_resource_action.long_term_backup_schedule[0].method == "PATCH"
    error_message = "Schedule must be updated separately with the PATCH method."
  }
}

run "disabled_schedule" {
  command = plan
  variables { long_term_backup_schedule = { enabled = false } }
  assert {
    condition     = azapi_resource_action.long_term_backup_schedule[0].body.properties.longTermBackupSchedule.isDisabled && azapi_resource_action.long_term_backup_schedule[0].method == "PATCH"
    error_message = "Disable must send isDisabled and use PATCH."
  }
  assert {
    condition     = length(keys(azapi_resource_action.long_term_backup_schedule[0].body.properties.longTermBackupSchedule)) == 1
    error_message = "Disable must omit optional enabled schedule fields."
  }
}

run "reject_both_storage_units" {
  command = plan
  variables { data_storage_size_in_gbs = 32 }
  expect_failures = [azapi_resource.adbs]
}

run "reject_ajd_custom_charset" {
  command = plan
  variables {
    db_workload   = "AJD"
    character_set = "WE8MSWIN1252"
  }
  expect_failures = [azapi_resource.adbs]
}

run "reject_edition_without_byol" {
  command = plan
  variables { database_edition = "StandardEdition" }
  expect_failures = [azapi_resource.adbs]
}

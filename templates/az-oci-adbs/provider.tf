terraform {
  required_version = ">= 1.9.2, < 2.0"
  backend "local" {}

  required_providers {
    # https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 3.116, < 5.0"
    }
    # https://registry.terraform.io/providers/Azure/azapi/latest/docs
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

provider "azapi" {
}


provider "azurerm" {
  features {}
}
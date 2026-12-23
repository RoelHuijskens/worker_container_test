terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

variable "storage_account_name" {
  description = "Globally unique storage account name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "The storage account name must contain 3-24 lowercase letters and digits."
  }

  default = "a_test_storage_account"
}

variable "resource_group_name" {
  description = "Existing resource group name."
  type        = string
  default     = "test_app_job"
}

variable "location" {
  description = "Azure region for the storage account."
  type        = string
  default     = "swedencentral"
}

variable "container_names" {
  description = "Names of the private blob containers."
  type        = set(string)

  validation {
    condition = length(var.container_names) > 0 && alltrue([
      for name in var.container_names :
      length(name) >= 3 && length(name) <= 63 &&
      can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", name))
    ])
    error_message = "Provide at least one valid Azure blob container name."
  }
}

resource "azurerm_storage_account" "job" {
  name                            = var.storage_account_name
  resource_group_name             = var.resource_group_name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
}

resource "azurerm_storage_container" "job" {
  for_each              = var.container_names
  name                  = each.value
  storage_account_id    = azurerm_storage_account.job.id
  container_access_type = "private"
}

output "storage_account_name" {
  value = azurerm_storage_account.job.name
}

output "container_names" {
  value = sort(tolist(var.container_names))
}

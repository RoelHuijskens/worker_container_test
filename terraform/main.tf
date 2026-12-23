terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }

    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  storage_use_azuread = true
  features {}
}

data "azuread_client_config" "current" {}
data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "registry" {
  name     = "test_app_job"
  location = "swedencentral"
}

resource "azurerm_container_registry" "registry" {
  name                = "roelsregistry"
  resource_group_name = azurerm_resource_group.registry.name
  location            = azurerm_resource_group.registry.location
  sku                 = "Basic"
  admin_enabled       = false
}

resource "azurerm_log_analytics_workspace" "container_apps" {
  name                = "worker-container-logs"
  location            = var.container_apps_location
  resource_group_name = azurerm_resource_group.registry.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

resource "azurerm_container_app_environment" "container_apps" {
  name                       = "worker-container-environment-deroelh"
  location                   = var.container_apps_location
  resource_group_name        = azurerm_resource_group.registry.name
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.container_apps.id

  workload_profile {
    maximum_count = 0
    minimum_count = 0
    name = "Consumption"
    workload_profile_type = "Consumption"
  }
  identity {type = "SystemAssigned"}
}

resource "azurerm_storage_account" "state" {
  name                            = "roelsstateofmind"
  resource_group_name             = azurerm_resource_group.registry.name
  location                        = azurerm_resource_group.registry.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false

  blob_properties {
    versioning_enabled = true
  }
}

resource "azurerm_storage_container" "state" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azurerm_storage_container" "job_logs" {
  name                  = "job-logs"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "job_logs" {
  storage_account_id = azurerm_storage_account.state.id

  rule {
    name    = "expire-job-logs"
    enabled = true

    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["${azurerm_storage_container.job_logs.name}/"]
    }

    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 30
      }

      snapshot {
        delete_after_days_since_creation_greater_than = 30
      }

      version {
        delete_after_days_since_creation = 30
      }
    }
  }
}

resource "azuread_application" "storage" {
  display_name = "worker-container-storage"
  owners       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "storage" {
  client_id = azuread_application.storage.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azurerm_role_assignment" "storage" {
  scope                            = azurerm_resource_group.registry.id
  role_definition_name             = "Storage Account Contributor"
  principal_id                     = azuread_service_principal.storage.object_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "state" {
  scope                            = azurerm_storage_container.state.id
  role_definition_name             = "Storage Blob Data Contributor"
  principal_id                     = azuread_service_principal.storage.object_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_container_app_job" "container_job" {
  name                         = "worker-container-job"
  location                     = var.container_apps_location
  resource_group_name          = azurerm_resource_group.registry.name
  container_app_environment_id = azurerm_container_app_environment.container_apps.id

  replica_timeout_in_seconds = 3600
  replica_retry_limit        = 0

  workload_profile_name = "Consumption"

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type = "SystemAssigned"
  }

  registry {
    server   = azurerm_container_registry.registry.login_server
    identity = "system"
  }

  template {
    volume {
      name         = "roelvolume"
      storage_type = "AzureFile"
      storage_name = "roelmount"
    }

    container {
      name   = "worker-container-job"
      image  = "${azurerm_container_registry.registry.login_server}/storage-container-job:latest"
      cpu    = 0.25
      memory = "0.5Gi"

      volume_mounts {
        name = "roelvolume"
        path = "/inputs"
      }

      env {
        name  = "ARM_SUBSCRIPTION_ID"
        value = data.azurerm_client_config.current.subscription_id
      }

      env {
        name  = "ARM_TENANT_ID"
        value = data.azuread_client_config.current.tenant_id
      }

      env {
        name  = "USE_AZURE_CLI_MANAGED_IDENTITY"
        value = "true"
      }

      env {
        name  = "ARM_USE_MSI"
        value = "false"
      }

      env {
        name  = "ARM_USE_CLI"
        value = "true"
      }

      env {
        name  = "TF_VAR_storage_account_name"
        value = var.container_job_storage_account_name
      }

      env {
        name  = "JOB_TFVARS_FILE"
        value = "/inputs/inputs.auto.tfvars"
      }

      env {
        name  = "JOB_LOG_STORAGE_ACCOUNT"
        value = azurerm_storage_account.state.name
      }

      env {
        name  = "JOB_LOG_CONTAINER"
        value = azurerm_storage_container.job_logs.name
      }
    }
  }
}

resource "azurerm_role_assignment" "container_job_acr_pull" {
  scope                            = azurerm_container_registry.registry.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_container_app_job.container_job.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "container_job_storage" {
  scope                            = azurerm_resource_group.registry.id
  role_definition_name             = "Storage Account Contributor"
  principal_id                     = azurerm_container_app_job.container_job.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "container_job_state" {
  scope                            = azurerm_storage_container.state.id
  role_definition_name             = "Storage Blob Data Contributor"
  principal_id                     = azurerm_container_app_job.container_job.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}

resource "azurerm_role_assignment" "container_job_logs" {
  scope                            = azurerm_storage_container.job_logs.id
  role_definition_name             = "Storage Blob Data Contributor"
  principal_id                     = azurerm_container_app_job.container_job.identity[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
}
